local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AreasConfig = require(ReplicatedStorage.Shared.Configs.AreasConfig)

local AnimalsConfig = {}

-- Per animal:
--   MoneyPerSecond      Cash/s at a scale roll of 1 (see GetSizeMoneyMultiplier
--                       in AnimalsService for how size scales it)
--   Rarity              which rarity-specific card/stat template it uses
--   BaseScale           Model:ScaleTo factor at a scale roll of 1
--   Image               its icon (Index, inventory, popups)
-- The area an animal lives in, and how often it spawns there, come from
-- AreasConfig.Areas. Its model is ServerStorage.ServerAssets.Animals.<name>; it hatches
-- from its area's egg (AreasConfig.Eggs).
AnimalsConfig.Pets = {
	-- GreenFields
	Chicken = {
		MoneyPerSecond = 10,
		Rarity = "Common",
		BaseScale = 0.2790,
		Image = "rbxassetid://87325198896135",
		MutationImages = {
			Gold = "rbxassetid://139337488776675",
			Diamond = "rbxassetid://105863765303530",
			Rainbow = "rbxassetid://115223658647090",
		},
	},
	["Pipi Avocado"] = {
		MoneyPerSecond = 25,
		Rarity = "Common",
		BaseScale = 0.7656,
		Image = "rbxassetid://102577179201630",
		MutationImages = {
			Gold = "rbxassetid://86983065932982",
			Diamond = "rbxassetid://134219267766837",
			Rainbow = "rbxassetid://126659184377508",
		},
	},
	["Pipi Kiwi"] = {
		MoneyPerSecond = 50,
		Rarity = "Common",
		BaseScale = 0.5386,
		Image = "rbxassetid://103228762850539",
		MutationImages = {
			Gold = "rbxassetid://128381205890270",
			Diamond = "rbxassetid://91745819476209",
			Rainbow = "rbxassetid://131833041116305",
		},
	},
	CapyBara = {
		MoneyPerSecond = 75,
		Rarity = "UnCommon",
		BaseScale = 0.8712,
		Image = "rbxassetid://88006449559002",
		MutationImages = {
			Gold = "rbxassetid://70369984301491",
			Diamond = "rbxassetid://100788285595504",
			Rainbow = "rbxassetid://103809663119747",
		},
	},
	Raccoon = {
		MoneyPerSecond = 100,
		Rarity = "UnCommon",
		BaseScale = 0.7592,
		Image = "rbxassetid://119216709665047",
		MutationImages = {
			Gold = "rbxassetid://101110011347009",
			Diamond = "rbxassetid://86219973381896",
			Rainbow = "rbxassetid://100739795564028",
		},
	},
	Wolf = {
		MoneyPerSecond = 150,
		Rarity = "Rare",
		BaseScale = 0.8861,
		Image = "rbxassetid://84573741346069",
		MutationImages = {
			Gold = "rbxassetid://86319154015416",
			Diamond = "rbxassetid://139752531884756",
			Rainbow = "rbxassetid://131410906305153",
		},
	},

	-- WetLands
	Goose = {
		MoneyPerSecond = 75,
		Rarity = "Rare",
		BaseScale = 0.3999,
		Image = "rbxassetid://81538692660376",
		MutationImages = {
			Gold = "rbxassetid://120637941021186",
			Diamond = "rbxassetid://84549648438719",
			Rainbow = "rbxassetid://121365488248624",
		},
	},
	["Bombardino Crocodilo"] = {
		MoneyPerSecond = 100,
		Rarity = "Rare",
		BaseScale = 0.6701,
		Image = "rbxassetid://115836725179101",
		MutationImages = {
			Gold = "rbxassetid://108989359350798",
			Diamond = "rbxassetid://76719285371693",
			Rainbow = "rbxassetid://98647101450754",
		},
	},
	["Bombombini Gusini"] = {
		MoneyPerSecond = 130,
		Rarity = "Rare",
		BaseScale = 0.5853,
		Image = "rbxassetid://105070264203710",
		MutationImages = {
			Gold = "rbxassetid://129283670422544",
			Diamond = "rbxassetid://115780339727481",
			Rainbow = "rbxassetid://71264151130182",
		},
	},
	["Ruota Rana"] = {
		MoneyPerSecond = 160,
		Rarity = "Epic",
		BaseScale = 0.7971,
		Image = "rbxassetid://112804643962007",
		MutationImages = {
			Gold = "rbxassetid://101051091492977",
			Diamond = "rbxassetid://123265929099863",
			Rainbow = "rbxassetid://104611189842546",
		},
	},
	Turtle = {
		MoneyPerSecond = 200,
		Rarity = "Epic",
		BaseScale = 0.4738,
		Image = "rbxassetid://77896801689258",
		MutationImages = {
			Gold = "rbxassetid://135549868392938",
			Diamond = "rbxassetid://122519046229348",
			Rainbow = "rbxassetid://125882204595951",
		},
	},
	Frog = {
		MoneyPerSecond = 300,
		Rarity = "Legendary",
		BaseScale = 0.5336,
		Image = "rbxassetid://102958959746423",
		MutationImages = {
			Gold = "rbxassetid://96951303397932",
			Diamond = "rbxassetid://102845836655419",
			Rainbow = "rbxassetid://83310822982542",
		},
	},

	-- SandLands
	Camel = {
		MoneyPerSecond = 200,
		Rarity = "Epic",
		BaseScale = 0.3661,
		Image = "rbxassetid://127213290198795",
		MutationImages = {
			Gold = "rbxassetid://83108233985461",
			Diamond = "rbxassetid://136683443683057",
			Rainbow = "rbxassetid://85342609830157",
		},
	},
	Elephant = {
		MoneyPerSecond = 300,
		Rarity = "Legendary",
		BaseScale = 0.3291,
		Image = "rbxassetid://91926676744621",
		MutationImages = {
			Gold = "rbxassetid://113671449087773",
			Diamond = "rbxassetid://96977223697625",
			Rainbow = "rbxassetid://103473899766892",
		},
	},
	["Fragilo Camilo"] = {
		MoneyPerSecond = 400,
		Rarity = "Legendary",
		BaseScale = 0.5967,
		Image = "rbxassetid://128948529659427",
		MutationImages = {
			Gold = "rbxassetid://89660179831599",
			Diamond = "rbxassetid://81263890010729",
			Rainbow = "rbxassetid://84963106073366",
		},
	},
	Spider = {
		MoneyPerSecond = 500,
		Rarity = "Mythic",
		BaseScale = 0.5163,
		Image = "rbxassetid://111495451652785",
		MutationImages = {
			Gold = "rbxassetid://74167498134726",
			Diamond = "rbxassetid://75709423591426",
			Rainbow = "rbxassetid://97953958061505",
		},
	},
	["Lirili Larila"] = {
		MoneyPerSecond = 600,
		Rarity = "Mythic",
		BaseScale = 0.4834,
		Image = "rbxassetid://94784182967894",
		MutationImages = {
			Gold = "rbxassetid://124897292628871",
			Diamond = "rbxassetid://76806001058005",
			Rainbow = "rbxassetid://133791823031888",
		},
	},
	Scorpion = {
		MoneyPerSecond = 1000,
		Rarity = "Cosmic",
		BaseScale = 0.4245,
		Image = "rbxassetid://117538563028814",
		MutationImages = {
			Gold = "rbxassetid://111168314394543",
			Diamond = "rbxassetid://96601392490837",
			Rainbow = "rbxassetid://105707655598058",
		},
	},

	-- WildWoods
	["Orangutini Ananasini"] = {
		MoneyPerSecond = 1250,
		Rarity = "Mythic",
		BaseScale = 0.6809,
		Image = "rbxassetid://109207281389294",
		MutationImages = {
			Gold = "rbxassetid://101327662005837",
			Diamond = "rbxassetid://99263346070290",
			Rainbow = "rbxassetid://111508351522403",
		},
	},
	["Udin Din Din Dun"] = {
		MoneyPerSecond = 1500,
		Rarity = "Mythic",
		BaseScale = 0.6424,
		Image = "rbxassetid://93280175698088",
		MutationImages = {
			Gold = "rbxassetid://99012655717420",
			Diamond = "rbxassetid://100165803618072",
			Rainbow = "rbxassetid://88763374180248",
		},
	},
	["Pandaccini Bananini"] = {
		MoneyPerSecond = 2000,
		Rarity = "Mythic",
		BaseScale = 0.6482,
		Image = "rbxassetid://85092789495495",
		MutationImages = {
			Gold = "rbxassetid://72139922097253",
			Diamond = "rbxassetid://134517426597735",
			Rainbow = "rbxassetid://133877028617515",
		},
	},
	["Chimpanzini Bananini"] = {
		MoneyPerSecond = 2500,
		Rarity = "Cosmic",
		BaseScale = 0.4148,
		Image = "rbxassetid://76826047905691",
		MutationImages = {
			Gold = "rbxassetid://115770608845437",
			Diamond = "rbxassetid://113634745918038",
			Rainbow = "rbxassetid://121933759216294",
		},
	},
	["Big Foot"] = {
		MoneyPerSecond = 3000,
		Rarity = "Cosmic",
		BaseScale = 0.3839,
		Image = "rbxassetid://129733658519141",
		MutationImages = {
			Gold = "rbxassetid://107748101317501",
			Diamond = "rbxassetid://119589622289072",
			Rainbow = "rbxassetid://123791830199701",
		},
	},
	Tiger = {
		MoneyPerSecond = 20_000,
		Rarity = "Secret",
		BaseScale = 0.4774,
		Image = "rbxassetid://111085165570615",
		MutationImages = {
			Gold = "rbxassetid://123310142706507",
			Diamond = "rbxassetid://128625978838417",
			Rainbow = "rbxassetid://106459400459582",
		},
	},

	-- FrozenLands
	["Frozen Tiger"] = {
		MoneyPerSecond = 5000,
		Rarity = "Mythic",
		BaseScale = 0.4774,
		Image = "rbxassetid://70894284061600",
		MutationImages = {
			Gold = "rbxassetid://70571612977909",
			Diamond = "rbxassetid://117856519753408",
			Rainbow = "rbxassetid://138504246299963",
		},
	},
	["Polar Bear"] = {
		MoneyPerSecond = 6000,
		Rarity = "Mythic",
		BaseScale = 0.3172,
		Image = "rbxassetid://124354704471847",
		MutationImages = {
			Gold = "rbxassetid://116261307375472",
			Diamond = "rbxassetid://128112473458730",
			Rainbow = "rbxassetid://124269432908319",
		},
	},
	Penguin = {
		MoneyPerSecond = 7000,
		Rarity = "Mythic",
		BaseScale = 0.4919,
		Image = "rbxassetid://86774216290309",
		MutationImages = {
			Gold = "rbxassetid://131097127974155",
			Diamond = "rbxassetid://101716395301802",
			Rainbow = "rbxassetid://78209856218870",
		},
	},
	["Frozen Scorpion"] = {
		MoneyPerSecond = 7500,
		Rarity = "Cosmic",
		BaseScale = 0.4245,
		Image = "rbxassetid://124159064004322",
		MutationImages = {
			Gold = "rbxassetid://113119208446627",
			Diamond = "rbxassetid://133999092707152",
			Rainbow = "rbxassetid://106988482615545",
		},
	},
	Mammoth = {
		MoneyPerSecond = 8000,
		Rarity = "Cosmic",
		BaseScale = 0.2453,
		Image = "rbxassetid://100738251651463",
		MutationImages = {
			Gold = "rbxassetid://118644254222769",
			Diamond = "rbxassetid://107878470893587",
			Rainbow = "rbxassetid://86000680830181",
		},
	},
	Yeti = {
		MoneyPerSecond = 35_000,
		Rarity = "Secret",
		BaseScale = 0.3839,
		Image = "rbxassetid://75449331235760",
		MutationImages = {
			Gold = "rbxassetid://79485907452616",
			Diamond = "rbxassetid://81807276395844",
			Rainbow = "rbxassetid://101812435913844",
		},
	},

	-- LavaLands
	["Lava Frog"] = {
		MoneyPerSecond = 12_000,
		Rarity = "Mythic",
		BaseScale = 0.5336,
		Image = "rbxassetid://106082372447894",
		MutationImages = {
			Gold = "rbxassetid://114851219311086",
			Diamond = "rbxassetid://125149370216372",
			Rainbow = "rbxassetid://77436985253345",
		},
	},
	["Lava Tiger"] = {
		MoneyPerSecond = 14_000,
		Rarity = "Cosmic",
		BaseScale = 0.4774,
		Image = "rbxassetid://121834196012808",
		MutationImages = {
			Gold = "rbxassetid://76392991359878",
			Diamond = "rbxassetid://99183745897554",
			Rainbow = "rbxassetid://97456849811764",
		},
	},
	["Lava Spider"] = {
		MoneyPerSecond = 17_000,
		Rarity = "Cosmic",
		BaseScale = 0.5163,
		Image = "rbxassetid://73327777476447",
		MutationImages = {
			Gold = "rbxassetid://99483310800420",
			Diamond = "rbxassetid://112050646718332",
			Rainbow = "rbxassetid://86339979827646",
		},
	},
	["Lava Scorpion"] = {
		MoneyPerSecond = 21_000,
		Rarity = "Cosmic",
		BaseScale = 0.4245,
		Image = "rbxassetid://98685978669592",
		MutationImages = {
			Gold = "rbxassetid://132440312742547",
			Diamond = "rbxassetid://120501383191689",
			Rainbow = "rbxassetid://74437110766035",
		},
	},
	["Lava Mammoth"] = {
		MoneyPerSecond = 25_000,
		Rarity = "Cosmic",
		BaseScale = 0.2453,
		Image = "rbxassetid://101969369048339",
		MutationImages = {
			Gold = "rbxassetid://71837632573868",
			Diamond = "rbxassetid://104762377175775",
			Rainbow = "rbxassetid://121343610671671",
		},
	},
	["Lava Turtle"] = {
		MoneyPerSecond = 50_000,
		Rarity = "Secret",
		BaseScale = 0.3786,
		Image = "rbxassetid://72397733862272",
		MutationImages = {
			Gold = "rbxassetid://120169492028637",
			Diamond = "rbxassetid://128386976640300",
			Rainbow = "rbxassetid://134185933384837",
		},
	},

	-- OceanDepths
	PufferFish = {
		MoneyPerSecond = 32_000,
		Rarity = "Mythic",
		BaseScale = 0.6814,
		Image = "rbxassetid://94909889668550",
		MutationImages = {
			Gold = "rbxassetid://113575148344699",
			Diamond = "rbxassetid://126856353708141",
			Rainbow = "rbxassetid://117519880543077",
		},
	},
	["Trippi Troppie"] = {
		MoneyPerSecond = 37_000,
		Rarity = "Mythic",
		BaseScale = 0.4931,
		Image = "rbxassetid://124864347129779",
		MutationImages = {
			Gold = "rbxassetid://70449628268858",
			Diamond = "rbxassetid://116358359993204",
			Rainbow = "rbxassetid://134192589751850",
		},
	},
	["Bananita Dolphinita"] = {
		MoneyPerSecond = 44_000,
		Rarity = "Cosmic",
		BaseScale = 0.7537,
		Image = "rbxassetid://70399528718018",
		MutationImages = {
			Gold = "rbxassetid://119324876709432",
			Diamond = "rbxassetid://125993559458727",
			Rainbow = "rbxassetid://111642141949639",
		},
	},
	["Tralalero Tralala"] = {
		MoneyPerSecond = 55_000,
		Rarity = "Cosmic",
		BaseScale = 0.5119,
		Image = "rbxassetid://87027622531974",
		MutationImages = {
			Gold = "rbxassetid://99680598645229",
			Diamond = "rbxassetid://87068690497663",
			Rainbow = "rbxassetid://93940698757345",
		},
	},
	MantaRay = {
		MoneyPerSecond = 66_000,
		Rarity = "Secret",
		BaseScale = 0.4478,
		Image = "rbxassetid://140390660535394",
		MutationImages = {
			Gold = "rbxassetid://84237819123347",
			Diamond = "rbxassetid://114320752212892",
			Rainbow = "rbxassetid://135195553480083",
		},
	},
	Kraken = {
		MoneyPerSecond = 250_000,
		Rarity = "Eternal",
		BaseScale = 0.3310,
		Image = "rbxassetid://136255739772405",
		MutationImages = {
			Gold = "rbxassetid://103809712496306",
			Diamond = "rbxassetid://110251465077480",
			Rainbow = "rbxassetid://127940930512387",
		},
	},

	-- AncientLands
	Dodo = {
		MoneyPerSecond = 82_000,
		Rarity = "Mythic",
		BaseScale = 0.4637,
		Image = "rbxassetid://105047309248728",
		MutationImages = {
			Gold = "rbxassetid://79245712215021",
			Diamond = "rbxassetid://104155719790165",
			Rainbow = "rbxassetid://115333582531769",
		},
	},
	["Nuclearo Dinossauro"] = {
		MoneyPerSecond = 96_000,
		Rarity = "Mythic",
		BaseScale = 0.4571,
		Image = "rbxassetid://130055527627897",
		MutationImages = {
			Gold = "rbxassetid://137816200753304",
			Diamond = "rbxassetid://100465859510398",
			Rainbow = "rbxassetid://121072701631573",
		},
	},
	Pterodactyl = {
		MoneyPerSecond = 115_000,
		Rarity = "Mythic",
		BaseScale = 0.3501,
		Image = "rbxassetid://73296123570424",
		MutationImages = {
			Gold = "rbxassetid://88225279739532",
			Diamond = "rbxassetid://114029432465036",
			Rainbow = "rbxassetid://111879896738357",
		},
	},
	Stegosaurus = {
		MoneyPerSecond = 140_000,
		Rarity = "Cosmic",
		BaseScale = 0.4703,
		Image = "rbxassetid://87355976277581",
		MutationImages = {
			Gold = "rbxassetid://127835963136823",
			Diamond = "rbxassetid://85359111401602",
			Rainbow = "rbxassetid://139855871228918",
		},
	},
	Triceratops = {
		MoneyPerSecond = 170_000,
		Rarity = "Secret",
		BaseScale = 0.3536,
		Image = "rbxassetid://111380180638501",
		MutationImages = {
			Gold = "rbxassetid://75759330201736",
			Diamond = "rbxassetid://122426888760397",
			Rainbow = "rbxassetid://115115542284186",
		},
	},
	["T-Rex"] = {
		MoneyPerSecond = 340_000,
		Rarity = "Eternal",
		BaseScale = 0.2858,
		Image = "rbxassetid://71112767985698",
		MutationImages = {
			Gold = "rbxassetid://124882327106696",
			Diamond = "rbxassetid://137539102757117",
			Rainbow = "rbxassetid://92225099990927",
		},
	},

	-- CosmicLands
	["Meteor Axolotl"] = {
		MoneyPerSecond = 90_000,
		Rarity = "Legendary",
		BaseScale = 0.4176,
		Image = "rbxassetid://140041638644777",
		MutationImages = {
			Gold = "rbxassetid://75371043305441",
			Diamond = "rbxassetid://132002077410739",
			Rainbow = "rbxassetid://112976587867228",
		},
	},
	["Nebula Owl"] = {
		MoneyPerSecond = 100_000,
		Rarity = "Legendary",
		BaseScale = 0.4642,
		Image = "rbxassetid://128461489432493",
		MutationImages = {
			Gold = "rbxassetid://98580188269572",
			Diamond = "rbxassetid://133970496971252",
			Rainbow = "rbxassetid://119434761638110",
		},
	},
	["Moon Rabbit"] = {
		MoneyPerSecond = 125_000,
		Rarity = "Mythic",
		BaseScale = 0.4367,
		Image = "rbxassetid://115368308299747",
		MutationImages = {
			Gold = "rbxassetid://80486444067894",
			Diamond = "rbxassetid://110181616449754",
			Rainbow = "rbxassetid://113800156262256",
		},
	},
	["Comet Fox"] = {
		MoneyPerSecond = 140_000,
		Rarity = "Cosmic",
		BaseScale = 0.5145,
		Image = "rbxassetid://118400337805841",
		MutationImages = {
			Gold = "rbxassetid://112780160573491",
			Diamond = "rbxassetid://77915536278885",
			Rainbow = "rbxassetid://76091039342491",
		},
	},
	["Star Whale"] = {
		MoneyPerSecond = 200_000,
		Rarity = "Secret",
		BaseScale = 0.4289,
		Image = "rbxassetid://83086868901510",
		MutationImages = {
			Gold = "rbxassetid://104106156496396",
			Diamond = "rbxassetid://118346454515628",
			Rainbow = "rbxassetid://89815780319463",
		},
	},
	["Saturn Turtle"] = {
		MoneyPerSecond = 500_000,
		Rarity = "Eternal",
		BaseScale = 0.5194,
		Image = "rbxassetid://84930764486411",
		MutationImages = {
			Gold = "rbxassetid://135414208878533",
			Diamond = "rbxassetid://119765268438031",
			Rainbow = "rbxassetid://73589877228556",
		},
	},

	-- CherryBlossom
	["Spring Hedgehog"] = {
		MoneyPerSecond = 100_000,
		Rarity = "Legendary",
		BaseScale = 0.4574,
		Image = "rbxassetid://123148493207758",
		MutationImages = {
			Gold = "rbxassetid://75211756812883",
			Diamond = "rbxassetid://122562655987267",
			Rainbow = "rbxassetid://111889926086542",
		},
	},
	["Cherry Crane"] = {
		MoneyPerSecond = 120_000,
		Rarity = "Mythic",
		BaseScale = 0.5215,
		Image = "rbxassetid://101916969110476",
		MutationImages = {
			Gold = "rbxassetid://133689352467532",
			Diamond = "rbxassetid://134350079933716",
			Rainbow = "rbxassetid://82482245780150",
		},
	},
	["Petal Moth"] = {
		MoneyPerSecond = 150_000,
		Rarity = "Mythic",
		BaseScale = 0.4700,
		Image = "rbxassetid://73430533822014",
		MutationImages = {
			Gold = "rbxassetid://127132316710315",
			Diamond = "rbxassetid://111583206266831",
			Rainbow = "rbxassetid://75950027310673",
		},
	},
	["Sakura Red Panda"] = {
		MoneyPerSecond = 180_000,
		Rarity = "Cosmic",
		BaseScale = 0.4409,
		Image = "rbxassetid://120648945350756",
		MutationImages = {
			Gold = "rbxassetid://118190401780727",
			Diamond = "rbxassetid://121683172856227",
			Rainbow = "rbxassetid://79301925489526",
		},
	},
	["Blossom Deer"] = {
		MoneyPerSecond = 250_000,
		Rarity = "Secret",
		BaseScale = 0.4305,
		Image = "rbxassetid://83337106169312",
		MutationImages = {
			Gold = "rbxassetid://110748666163758",
			Diamond = "rbxassetid://110133641996767",
			Rainbow = "rbxassetid://120300420298044",
		},
	},
	["Sakura Kitsune"] = {
		MoneyPerSecond = 500_000,
		Rarity = "Eternal",
		BaseScale = 0.3829,
		Image = "rbxassetid://113080701977815",
		MutationImages = {
			Gold = "rbxassetid://138882361332287",
			Diamond = "rbxassetid://110542374954407",
			Rainbow = "rbxassetid://138353582560814",
		},
	},

	-- Enchanted Mushroom Forest
	["Mushroom Snail"] = {
		MoneyPerSecond = 120_000,
		Rarity = "Legendary",
		BaseScale = 0.4547,
		Image = "rbxassetid://123740458433481",
		MutationImages = {
			Gold = "rbxassetid://139284754500991",
			Diamond = "rbxassetid://121212791928811",
			Rainbow = "rbxassetid://73282993981317",
		},
	},
	["GlowCap Frog"] = {
		MoneyPerSecond = 150_000,
		Rarity = "Mythic",
		BaseScale = 0.5511,
		Image = "rbxassetid://112866431497000",
		MutationImages = {
			Gold = "rbxassetid://138545283514152",
			Diamond = "rbxassetid://74798003339004",
			Rainbow = "rbxassetid://117826723990761",
		},
	},
	["Spore Beetle"] = {
		MoneyPerSecond = 180_000,
		Rarity = "Mythic",
		BaseScale = 0.4300,
		Image = "rbxassetid://102295379222779",
		MutationImages = {
			Gold = "rbxassetid://106819360689947",
			Diamond = "rbxassetid://95297019446904",
			Rainbow = "rbxassetid://94601961029474",
		},
	},
	["Bluecap Salamander"] = {
		MoneyPerSecond = 220_000,
		Rarity = "Cosmic",
		BaseScale = 0.4225,
		Image = "rbxassetid://92661329626114",
		MutationImages = {
			Gold = "rbxassetid://108595144978749",
			Diamond = "rbxassetid://108229775729547",
			Rainbow = "rbxassetid://76232102711717",
		},
	},
	["Mushroom Bat"] = {
		MoneyPerSecond = 300_000,
		Rarity = "Secret",
		BaseScale = 0.6472,
		Image = "rbxassetid://106927704766690",
		MutationImages = {
			Gold = "rbxassetid://91587094956113",
			Diamond = "rbxassetid://90505839853250",
			Rainbow = "rbxassetid://94766861870065",
		},
	},
	["Mushroom Golem"] = {
		MoneyPerSecond = 600_000,
		Rarity = "Eternal",
		BaseScale = 0.2768,
		Image = "rbxassetid://115834256925878",
		MutationImages = {
			Gold = "rbxassetid://88728289716877",
			Diamond = "rbxassetid://132674985680723",
			Rainbow = "rbxassetid://121641160437532",
		},
	},

	-- Stormpeak Highlands
	["Storm Eagle"] = {
		MoneyPerSecond = 150_000,
		Rarity = "Legendary",
		BaseScale = 0.4605,
		Image = "rbxassetid://78946495152929",
		MutationImages = {
			Gold = "rbxassetid://95554698913436",
			Diamond = "rbxassetid://77938075834286",
			Rainbow = "rbxassetid://129719035925085",
		},
	},
	["Thunder Deer"] = {
		MoneyPerSecond = 185_000,
		Rarity = "Mythic",
		BaseScale = 0.5158,
		Image = "rbxassetid://134314426695534",
		MutationImages = {
			Gold = "rbxassetid://91916415118298",
			Diamond = "rbxassetid://126116649406498",
			Rainbow = "rbxassetid://131251785538089",
		},
	},
	["Lightining Lizard"] = {
		MoneyPerSecond = 220_000,
		Rarity = "Mythic",
		BaseScale = 0.4543,
		Image = "rbxassetid://84594785891966",
		MutationImages = {
			Gold = "rbxassetid://95399459247504",
			Diamond = "rbxassetid://116246072093284",
			Rainbow = "rbxassetid://84950766951000",
		},
	},
	["Thunder Bear"] = {
		MoneyPerSecond = 270_000,
		Rarity = "Cosmic",
		BaseScale = 0.4145,
		Image = "rbxassetid://118803615806822",
		MutationImages = {
			Gold = "rbxassetid://104524617079367",
			Diamond = "rbxassetid://85555275267636",
			Rainbow = "rbxassetid://117016400624607",
		},
	},
	["Cloud Lynx"] = {
		MoneyPerSecond = 380_000,
		Rarity = "Secret",
		BaseScale = 0.6221,
		Image = "rbxassetid://91138023737514",
		MutationImages = {
			Gold = "rbxassetid://135996778056871",
			Diamond = "rbxassetid://87448094536195",
			Rainbow = "rbxassetid://133754971940004",
		},
	},
	["Storm Griffin"] = {
		MoneyPerSecond = 750_000,
		Rarity = "Eternal",
		BaseScale = 0.5039,
		Image = "rbxassetid://136588677789766",
		MutationImages = {
			Gold = "rbxassetid://111162639542152",
			Diamond = "rbxassetid://91938760999909",
			Rainbow = "rbxassetid://100534623850559",
		},
	},
}

function AnimalsConfig.GetRarity(animalName: string): string?
	local petConfig = AnimalsConfig.Pets[animalName]
	return petConfig and petConfig.Rarity
end

function AnimalsConfig.GetMoneyPerSecond(animalName: string): number
	local petConfig = AnimalsConfig.Pets[animalName]
	return petConfig and petConfig.MoneyPerSecond
end

function AnimalsConfig.GetArea(animalName: string): string?
	return AreasConfig.GetAreaOfAnimal(animalName)
end

-- Weakest first. The Index lists rarities in this order, and RarityRank
-- compares them (a reveal's hype, the Index's sorting).
AnimalsConfig.RARITY_ORDER = { "Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Secret", "Cosmic", "Eternal" }

-- A rarity's place in RARITY_ORDER (1 = Common), or 0 for an unknown one.
function AnimalsConfig.RarityRank(rarity: string?): number
	return rarity and table.find(AnimalsConfig.RARITY_ORDER, rarity) or 0
end

-- Size roll every hatched animal gets, multiplied onto its BaseScale. Climbs
-- SCALE_ROLL_MIN..SCALE_ROLL_MAX one whole-unit step at a time - each step has
-- a chance to keep climbing before finally picking a continuous value inside
-- wherever it stopped, so higher rolls are geometrically rarer than lower
-- ones. luckMultiplier (optional, defaults to no bonus) raises the per-step
-- continue chance via an odds multiplier, so it can never mathematically
-- exceed 100% no matter how large the multiplier is.
AnimalsConfig.SCALE_ROLL_MIN = 1
AnimalsConfig.SCALE_ROLL_MAX = 100

-- Chance of climbing to the next whole-unit step at 1x luck. Lower = harder to
-- reach high rolls even before luck.
AnimalsConfig.SCALE_ROLL_BASE_CONTINUE_CHANCE = 0.5

-- Dampens how fast a luck multiplier raises the per-step continue chance
-- (applied to luckMultiplier as an exponent before it scales the odds).
AnimalsConfig.SCALE_ROLL_LUCK_EXPONENT = 0.5

function AnimalsConfig.RollScale(luckMultiplier: number?): number
	local continueChance = AnimalsConfig.SCALE_ROLL_BASE_CONTINUE_CHANCE
	if luckMultiplier and luckMultiplier ~= 1 then
		local odds = continueChance / (1 - continueChance)
		local luckedOdds = odds * (luckMultiplier ^ AnimalsConfig.SCALE_ROLL_LUCK_EXPONENT)
		continueChance = luckedOdds / (1 + luckedOdds)
	end

	local min, max = AnimalsConfig.SCALE_ROLL_MIN, AnimalsConfig.SCALE_ROLL_MAX
	local currentUpper = min + 1
	while currentUpper < max and math.random() < continueChance do
		currentUpper += 1
	end

	return min + math.random() * (currentUpper - min)
end

-- How rare a roll is at no luck, as N in "1 in N": the chance of RollScale
-- climbing to the whole step `roll` sits in. 1 to 2 is every roll, 2 to 3 one
-- in 2, and each step after halves it again (at the base continue chance).
function AnimalsConfig.GetRollOdds(roll: number): number
	local steps = math.max(math.floor(roll) - AnimalsConfig.SCALE_ROLL_MIN, 0)
	return math.round((1 / AnimalsConfig.SCALE_ROLL_BASE_CONTINUE_CHANCE) ^ steps)
end

-- What a size roll is called, smallest first: a roll at or above MinRoll
-- gets that Name (the egg's climb and the reveal's size label), drawn in
-- Color.
AnimalsConfig.SIZE_TIERS = {
	{ MinRoll = 1, Name = "Normal", Color = Color3.fromRGB(255, 255, 255) },
	{ MinRoll = 2, Name = "Big", Color = Color3.fromRGB(150, 255, 140) },
	{ MinRoll = 3, Name = "Large", Color = Color3.fromRGB(120, 205, 255) },
	{ MinRoll = 5, Name = "Huge", Color = Color3.fromRGB(225, 150, 255) },
	{ MinRoll = 8, Name = "Giant", Color = Color3.fromRGB(255, 215, 80) },
	{ MinRoll = 12, Name = "Colossal", Color = Color3.fromRGB(255, 120, 95) },
	{ MinRoll = 20, Name = "Titanic", Color = Color3.fromRGB(255, 70, 160) },
} :: { { MinRoll: number, Name: string, Color: Color3 } }

-- The SIZE_TIERS entry a roll falls in.
function AnimalsConfig.GetSizeTier(roll: number): { MinRoll: number, Name: string, Color: Color3 }
	local tiers = AnimalsConfig.SIZE_TIERS
	for index = #tiers, 1, -1 do
		if roll >= tiers[index].MinRoll then
			return tiers[index]
		end
	end
	return tiers[1]
end

-- The Model:ScaleTo factor for an animal at a given roll - what's persisted
-- as an owned animal's Scale.
function AnimalsConfig.GetScaleForRoll(animalName: string, roll: number): number
	local petConfig = AnimalsConfig.Pets[animalName]
	return (petConfig and petConfig.BaseScale or 1) * roll
end

-- The roll back out of a persisted Scale (inverse of GetScaleForRoll).
function AnimalsConfig.GetRollForScale(animalName: string, scale: number): number
	local petConfig = AnimalsConfig.Pets[animalName]
	local baseScale = petConfig and petConfig.BaseScale
	return if baseScale and baseScale > 0 then scale / baseScale else 1
end
-- Wandering: how often (and how quickly) an idle base animal picks a new
-- spot inside its base and walks there. Wander bounds themselves are derived
-- from the base's own bounding box at pick time (see AnimalsService.PickWanderTarget),
-- not a fixed radius here - a bigger/upgraded base naturally gives more room
-- to roam.
AnimalsConfig.WANDER_MAX_ATTEMPTS = 10 -- ground-snap retries per wander target pick
AnimalsConfig.WANDER_INTERVAL_MIN = 2
AnimalsConfig.WANDER_INTERVAL_MAX = 5
AnimalsConfig.WALK_SPEED = 8
AnimalsConfig.THINK_INTERVAL = 0.5
AnimalsConfig.LOCOMOTION_STEP = 0.2
AnimalsConfig.REPATH_DISTANCE = 4
AnimalsConfig.ARRIVE_EPSILON = 1.5

-- Happy state: right after an animal is placed into the base (click-placed or
-- equipped from the EquipAnimals UI - not on rejoin or after a ride), it runs
-- laps around its owner, hopping the whole way, with a speech bubble over its
-- head, then goes back to wandering. Only starts if the owner is in the base;
-- if they walk out mid-lap it keeps circling the last spot they stood in the
-- base instead of following them out.
AnimalsConfig.HAPPY_DURATION = 5
AnimalsConfig.HAPPY_RUN_SPEED = 22
-- Studs between the owner and the animal's edge - the animal's own half-width
-- is added on top, so a big animal's lap doesn't clip through the player.
AnimalsConfig.HAPPY_CIRCLE_RADIUS = 5
-- How far around the circle (degrees) each steering target is aimed. Larger
-- keeps the animal from catching its target between locomotion steps; the
-- steering compensates so the lap still holds HAPPY_CIRCLE_RADIUS.
AnimalsConfig.HAPPY_LEAD_ANGLE = 60
-- Jump strength while happy - hops on every landing. The template's own
-- JumpPower comes back once the happy state ends.
AnimalsConfig.HAPPY_JUMP_POWER = 30
-- One is picked at random per happy animal.
AnimalsConfig.HAPPY_TEXTS = { "Mama!", "Pappa!" }
-- Speech bubble size relative to the StatsGui billboard it sits above (which
-- itself scales with the animal), so it reads the same on every animal size.
AnimalsConfig.HAPPY_BUBBLE_WIDTH_RATIO = 0.65
AnimalsConfig.HAPPY_BUBBLE_HEIGHT_RATIO = 0.45

AnimalsConfig.MONEY_POPUP_LIFETIME = 1 -- seconds the "+$X" popup stays visible before it's destroyed
AnimalsConfig.MONEY_POPUP_RISE_HEIGHT = 9 -- studs it drifts upward (added to the template's own StudsOffset) while fading

-- The picture of `animalName` in its mutation's look (its MutationImages), or
-- its normal one when there's none. "" for an unknown animal.
function AnimalsConfig.GetAnimalImage(animalName: string, mutation: string?): string
	local pet = AnimalsConfig.Pets[animalName]
	if not pet then
		return ""
	end
	return (mutation and pet.MutationImages and pet.MutationImages[mutation]) or pet.Image
end

return AnimalsConfig
