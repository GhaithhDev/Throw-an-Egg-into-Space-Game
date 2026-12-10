local EggsConfig = {}

-- Image is the egg's card icon. MutationImages (optional) holds the icon per
-- mutation name; a mutation without one falls back to Image. Read both
-- through GetEggImage.
EggsConfig.Eggs = {

	--GreenFields
	["Chicken Egg"] = {
		Rarity = "Common",
		GrowTime = 5,
		Image = "rbxassetid://85034884977174",
		MutationImages = {
			Gold = "rbxassetid://105925364541774",
			Diamond = "rbxassetid://108198639542636",
			Rainbow = "rbxassetid://137087054878335",
		},
	},
	["Pipi Avocado Egg"] = {
		Rarity = "Common",
		GrowTime = 5,
		Image = "rbxassetid://129591990276759",
		MutationImages = {
			Gold = "rbxassetid://105888514074930",
			Diamond = "rbxassetid://80155449337126",
			Rainbow = "rbxassetid://118350987657062",
		},
	},
	["Pipi Kiwi Egg"] = {
		Rarity = "Common",
		GrowTime = 6,
		Image = "rbxassetid://80052599930668",
		MutationImages = {
			Gold = "rbxassetid://110662424244339",
			Diamond = "rbxassetid://129443875040472",
			Rainbow = "rbxassetid://81031061707296",
		},
	},
	["CapyBara Egg"]  = {
		Rarity = "UnCommon",
		GrowTime = 8,
		Image = "rbxassetid://109092310797915",
		MutationImages = {
			Gold = "rbxassetid://90494396572552",
			Diamond = "rbxassetid://71017509544803",
			Rainbow = "rbxassetid://88581150009974",
		},
	},
	["Raccoon Egg"]  = {
		Rarity = "UnCommon",
		GrowTime = 10,
		Image = "rbxassetid://127630326648553",
		MutationImages = {
			Gold = "rbxassetid://76902180735216",
			Diamond = "rbxassetid://84214683863177",
			Rainbow = "rbxassetid://75102757683314",
		},
	},
	["Wolf Egg"]  = {
		Rarity = "Rare",
		GrowTime = 12,
		Image = "rbxassetid://76404685720724",
		MutationImages = {
			Gold = "rbxassetid://135567919527602",
			Diamond = "rbxassetid://72967629175076",
			Rainbow = "rbxassetid://119679745881396",
		},
	},
	--WetLands
	["Goose Egg"] = {
		Rarity = "Rare",
		GrowTime = 20,
		Image = "rbxassetid://110457552149286",
		MutationImages = {
			Gold = "rbxassetid://115625210671843",
			Diamond = "rbxassetid://105898263191522",
			Rainbow = "rbxassetid://110918404120380",
		},
	},
	["Bombardino Crocodilo Egg"] = {
		Rarity = "Rare",
		GrowTime = 25,
		Image = "rbxassetid://135747283244321",
		MutationImages = {
			Gold = "rbxassetid://97257409368975",
			Diamond = "rbxassetid://89759444588316",
			Rainbow = "rbxassetid://75842087234547",
		},
	},
	["Bombombini Gusini Egg"] = {
		Rarity = "Rare",
		GrowTime = 30,
		Image = "rbxassetid://92169554872556",
		MutationImages = {
			Gold = "rbxassetid://131589597174960",
			Diamond = "rbxassetid://73367429075648",
			Rainbow = "rbxassetid://78647822542173",
		},
	},
	["Ruota Rana Egg"] = {
		Rarity = "Epic",
		GrowTime = 40,
		Image = "rbxassetid://134769819333160",
		MutationImages = {
			Gold = "rbxassetid://115765741934693",
			Diamond = "rbxassetid://90844058931915",
			Rainbow = "rbxassetid://89716669475132",
		},
	},
	["Turtle Egg"] = {
		Rarity = "Epic",
		GrowTime = 50,
		Image = "rbxassetid://101100908981022",
		MutationImages = {
			Gold = "rbxassetid://80192548269957",
			Diamond = "rbxassetid://82102006544304",
			Rainbow = "rbxassetid://107098326647579",
		},
	},
	["Frog Egg"] = {
		Rarity = "Legendary",
		GrowTime = 60,
		Image = "rbxassetid://85582265533860",
		MutationImages = {
			Gold = "rbxassetid://93683370848370",
			Diamond = "rbxassetid://94907295643889",
			Rainbow = "rbxassetid://126733795970901",
		},
	},

	--SandLands
	["Camel Egg"] = {
		Rarity = "Epic",
		GrowTime = 40,
		Image = "rbxassetid://109153965400545",
		MutationImages = {
			Gold = "rbxassetid://89398463950488",
			Diamond = "rbxassetid://73077614962060",
			Rainbow = "rbxassetid://106898398623382",
		},
	},
	["Elephant Egg"] = {
		Rarity = "Legendary",
		GrowTime = 50,
		Image = "rbxassetid://82054941309722",
		MutationImages = {
			Gold = "rbxassetid://113589465671085",
			Diamond = "rbxassetid://104665922090065",
			Rainbow = "rbxassetid://112087636149460",
		},
	},
	["Fragilo Camilo Egg"] = {
		Rarity = "Legendary",
		GrowTime = 60,
		Image = "rbxassetid://73678154157223",
		MutationImages = {
			Gold = "rbxassetid://127422114899980",
			Diamond = "rbxassetid://79554978316004",
			Rainbow = "rbxassetid://73284731094039",
		},
	},
	["Spider Egg"] = {
		Rarity = "Mythic",
		GrowTime = 75,
		Image = "rbxassetid://83263254418434",
		MutationImages = {
			Gold = "rbxassetid://138940736309085",
			Diamond = "rbxassetid://73036418960140",
			Rainbow = "rbxassetid://127706767638434",
		},
	},
	["Lirili Larila Egg"] = {
		Rarity = "Mythic",
		GrowTime = 90,
		Image = "rbxassetid://139878347485781",
		MutationImages = {
			Gold = "rbxassetid://82180884308774",
			Diamond = "rbxassetid://77200492868937",
			Rainbow = "rbxassetid://111136213299943",
		},
	},
	["Scorpion Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 120,
		Image = "rbxassetid://87937450003667",
		MutationImages = {
			Gold = "rbxassetid://130835989179008",
			Diamond = "rbxassetid://108012474286138",
			Rainbow = "rbxassetid://82919161343574",
		},
	},

	--WildWoods
	["Tiger Egg"] = {
		Rarity = "Secret",
		GrowTime = 240,
		Image = "rbxassetid://132945451887495",
		MutationImages = {
			Gold = "rbxassetid://79613600397865",
			Diamond = "rbxassetid://81215067096066",
			Rainbow = "rbxassetid://100775945361551",
		},
	},
	["Orangutini Ananasini Egg"] = {
		Rarity = "Mythic",
		GrowTime = 90,
		Image = "rbxassetid://81738919866853",
		MutationImages = {
			Gold = "rbxassetid://95563221055619",
			Diamond = "rbxassetid://132005134869619",
			Rainbow = "rbxassetid://102907599237831",
		},
	},
	["Udin Din Din Dun Egg"] = {
		Rarity = "Mythic",
		GrowTime = 100,
		Image = "rbxassetid://109701204252666",
		MutationImages = {
			Gold = "rbxassetid://137884356778556",
			Diamond = "rbxassetid://127354837818701",
			Rainbow = "rbxassetid://128335002894565",
		},
	},
	["Pandaccini Bananini Egg"] = {
		Rarity = "Mythic",
		GrowTime = 120,
		Image = "rbxassetid://70495401012652",
		MutationImages = {
			Gold = "rbxassetid://94993075936514",
			Diamond = "rbxassetid://103644622402250",
			Rainbow = "rbxassetid://89514885132505",
		},
	},
	["Chimpanzini Bananini Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 140,
		Image = "rbxassetid://95661781807689",
		MutationImages = {
			Gold = "rbxassetid://122666877038220",
			Diamond = "rbxassetid://71746473709610",
			Rainbow = "rbxassetid://123620165062494",
		},
	},
	["Big Foot Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 160,
		Image = "rbxassetid://139571075082785",
		MutationImages = {
			Gold = "rbxassetid://81047044584035",
			Diamond = "rbxassetid://125284565159880",
			Rainbow = "rbxassetid://76076334784230",
		},
	},

	--FrozenLands
	["Mammoth Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 250,
		Image = "rbxassetid://106450106755525",
		MutationImages = {
			Gold = "rbxassetid://103439321224462",
			Diamond = "rbxassetid://107224329003181",
			Rainbow = "rbxassetid://78327531638193",
		},
	},
	["Frozen Tiger Egg"] = {
		Rarity = "Mythic",
		GrowTime = 150,
		Image = "rbxassetid://112231323447522",
		MutationImages = {
			Gold = "rbxassetid://128092814208587",
			Diamond = "rbxassetid://91785707497458",
			Rainbow = "rbxassetid://85828505099924",
		},
	},
	["Polar Bear Egg"] = {
		Rarity = "Mythic",
		GrowTime = 170,
		Image = "rbxassetid://85790162566023",
		MutationImages = {
			Gold = "rbxassetid://71485646912221",
			Diamond = "rbxassetid://123647423877659",
			Rainbow = "rbxassetid://99642031111611",
		},
	},
	["Penguin Egg"] = {
		Rarity = "Mythic",
		GrowTime = 190,
		Image = "rbxassetid://116299823600031",
		MutationImages = {
			Gold = "rbxassetid://128417863718171",
			Diamond = "rbxassetid://86562472300099",
			Rainbow = "rbxassetid://80951961273463",
		},
	},
	["Frozen Scorpion Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 220,
		Image = "rbxassetid://84092216640394",
		MutationImages = {
			Gold = "rbxassetid://113238596055420",
			Diamond = "rbxassetid://111579092138862",
			Rainbow = "rbxassetid://104665308492577",
		},
	},
	["Yeti Egg"] = {
		Rarity = "Secret",
		GrowTime = 360,
		Image = "rbxassetid://107918171175208",
		MutationImages = {
			Gold = "rbxassetid://73733114247107",
			Diamond = "rbxassetid://103649567869752",
			Rainbow = "rbxassetid://95716432887333",
		},
	},

	--LavaLands
	["Lava Frog Egg"] = {
		Rarity = "Mythic",
		GrowTime = 240,
		Image = "rbxassetid://96536153138237",
		MutationImages = {
			Gold = "rbxassetid://129951829896064",
			Diamond = "rbxassetid://138839836866828",
			Rainbow = "rbxassetid://140292330515250",
		},
	},
	["Lava Tiger Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 270,
		Image = "rbxassetid://85159863687501",
		MutationImages = {
			Gold = "rbxassetid://139674664701677",
			Diamond = "rbxassetid://92616088739707",
			Rainbow = "rbxassetid://78979316261299",
		},
	},
	["Lava Spider Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 300,
		Image = "rbxassetid://111746676785378",
		MutationImages = {
			Gold = "rbxassetid://97210045634205",
			Diamond = "rbxassetid://136247560238375",
			Rainbow = "rbxassetid://139859263962744",
		},
	},
	["Lava Scorpion Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 340,
		Image = "rbxassetid://75580298244795",
		MutationImages = {
			Gold = "rbxassetid://83154965223379",
			Diamond = "rbxassetid://115003328840612",
			Rainbow = "rbxassetid://101705985469344",
		},
	},
	["Lava Mammoth Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 380,
		Image = "rbxassetid://80690133528199",
		MutationImages = {
			Gold = "rbxassetid://103266189887550",
			Diamond = "rbxassetid://105612154323549",
			Rainbow = "rbxassetid://82213351042604",
		},
	},
	["Lava Turtle Egg"] = {
		Rarity = "Secret",
		GrowTime = 480,
		Image = "rbxassetid://83998691430435",
		MutationImages = {
			Gold = "rbxassetid://98632072613626",
			Diamond = "rbxassetid://80344022556874",
			Rainbow = "rbxassetid://108080960426363",
		},
	},

	--OceanDepths 
	["PufferFish Egg"] = {
		Rarity = "Mythic",
		GrowTime = 300,
		Image = "rbxassetid://103366139016103",
		MutationImages = {
			Gold = "rbxassetid://120100081014765",
			Diamond = "rbxassetid://94595459239299",
			Rainbow = "rbxassetid://82079125994485",
		},
	},
	["Trippi Troppie Egg"] = {
		Rarity = "Mythic",
		GrowTime = 340,
		Image = "rbxassetid://72843477064928",
		MutationImages = {
			Gold = "rbxassetid://81964295969631",
			Diamond = "rbxassetid://99760009834371",
			Rainbow = "rbxassetid://109895694612851",
		},
	},
	["Bananita Dolphinita Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 380,
		Image = "rbxassetid://137316849182000",
		MutationImages = {
			Gold = "rbxassetid://134482908269414",
			Diamond = "rbxassetid://111825446050362",
			Rainbow = "rbxassetid://108354584527314",
		},
	},
	["Tralalero Tralala Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 430,
		Image = "rbxassetid://117793640958086",
		MutationImages = {
			Gold = "rbxassetid://104672622845798",
			Diamond = "rbxassetid://92238386306698",
			Rainbow = "rbxassetid://84531752604214",
		},
	},
	["MantaRay Egg"] = {
		Rarity = "Secret",
		GrowTime = 480,
		Image = "rbxassetid://73655970046724",
		MutationImages = {
			Gold = "rbxassetid://109244314496029",
			Diamond = "rbxassetid://120064944448360",
			Rainbow = "rbxassetid://87875538826359",
		},
	},
	["Kraken Egg"] = {
		Rarity = "Eternal",
		GrowTime = 600,
		Image = "rbxassetid://111600213105624",
		MutationImages = {
			Gold = "rbxassetid://137341159712085",
			Diamond = "rbxassetid://138649216819904",
			Rainbow = "rbxassetid://81980904085391",
		},
	},

	--AncientLands
	["Dodo Egg"] = {
		Rarity = "Mythic",
		GrowTime = 420,
		Image = "rbxassetid://77939202494729",
		MutationImages = {
			Gold = "rbxassetid://130418562240826",
			Diamond = "rbxassetid://87070857841716",
			Rainbow = "rbxassetid://74551678961458",
		},
	},
	["Nuclearo Dinossauro Egg"] = {
		Rarity = "Mythic",
		GrowTime = 480,
		Image = "rbxassetid://119660452680546",
		MutationImages = {
			Gold = "rbxassetid://74545533932170",
			Diamond = "rbxassetid://98012814310771",
			Rainbow = "rbxassetid://70611184009251",
		},
	},
	["Pterodactyl Egg"] = {
		Rarity = "Mythic",
		GrowTime = 540,
		Image = "rbxassetid://127770453201975",
		MutationImages = {
			Gold = "rbxassetid://96429303668823",
			Diamond = "rbxassetid://138375663155305",
			Rainbow = "rbxassetid://139655908161357",
		},
	},
	["Stegosaurus Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 600,
		Image = "rbxassetid://80558211072293",
		MutationImages = {
			Gold = "rbxassetid://116538019667918",
			Diamond = "rbxassetid://130436668958164",
			Rainbow = "rbxassetid://135072974878740",
		},
	},
	["Triceratops Egg"] = {
		Rarity = "Secret",
		GrowTime = 720,
		Image = "rbxassetid://88578813898597",
		MutationImages = {
			Gold = "rbxassetid://70448955902693",
			Diamond = "rbxassetid://122988147496819",
			Rainbow = "rbxassetid://88433187593500",
		},
	},
	["T-Rex Egg"] = {
		Rarity = "Eternal",
		GrowTime = 900,
		Image = "rbxassetid://75108051831313",
		MutationImages = {
			Gold = "rbxassetid://80124378234387",
			Diamond = "rbxassetid://127757433551913",
			Rainbow = "rbxassetid://111295674027331",
		},
	},

	--CosmicLands
	["Meteor Axolotl Egg"] = {
		Rarity = "Legendary",
		GrowTime = 600,
		Image = "rbxassetid://105615962689623",
		MutationImages = {
			Gold = "rbxassetid://79314989914462",
			Diamond = "rbxassetid://82362140293055",
			Rainbow = "rbxassetid://77131047878588",
		},
	},
	["Nebula Owl Egg"] = {
		Rarity = "Legendary",
		GrowTime = 650,
		Image = "rbxassetid://89338767130175",
		MutationImages = {
			Gold = "rbxassetid://89723206337035",
			Diamond = "rbxassetid://74278034120388",
			Rainbow = "rbxassetid://125430520077046",
		},
	},
	["Moon Rabbit Egg"] = {
		Rarity = "Mythic",
		GrowTime = 700,
		Image = "rbxassetid://140035771050347",
		MutationImages = {
			Gold = "rbxassetid://103541398998773",
			Diamond = "rbxassetid://99382166808388",
			Rainbow = "rbxassetid://82732659420315",
		},
	},
	["Comet Fox Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 750,
		Image = "rbxassetid://75962638430351",
		MutationImages = {
			Gold = "rbxassetid://89872781801844",
			Diamond = "rbxassetid://92367191051587",
			Rainbow = "rbxassetid://124518986152110",
		},
	},
	["Star Whale Egg"] = {
		Rarity = "Secret",
		GrowTime = 800,
		Image = "rbxassetid://81992235471646",
		MutationImages = {
			Gold = "rbxassetid://128116053400992",
			Diamond = "rbxassetid://85958969332231",
			Rainbow = "rbxassetid://108002553190245",
		},
	},
	["Saturn Turtle Egg"] = {
		Rarity = "Eternal",
		GrowTime = 900,
		Image = "rbxassetid://125442912703333",
		MutationImages = {
			Gold = "rbxassetid://135951398332395",
			Diamond = "rbxassetid://94548010952668",
			Rainbow = "rbxassetid://123516639941446",
		},
	},

	--CherryBlossom
	["Spring Hedgehog Egg"] = {
		Rarity = "Legendary",
		GrowTime = 600,
		Image = "rbxassetid://129488205774534",
		MutationImages = {
			Gold = "rbxassetid://82367878702855",
			Diamond = "rbxassetid://79207026512437",
			Rainbow = "rbxassetid://116736831831843",
		},
	},
	["Cherry Crane Egg"] = {
		Rarity = "Mythic",
		GrowTime = 650,
		Image = "rbxassetid://84120713232033",
		MutationImages = {
			Gold = "rbxassetid://134739921856231",
			Diamond = "rbxassetid://75502801297278",
			Rainbow = "rbxassetid://97884383578040",
		},
	},
	["Petal Moth Egg"] = {
		Rarity = "Mythic",
		GrowTime = 700,
		Image = "rbxassetid://100253185343591",
		MutationImages = {
			Gold = "rbxassetid://108011988204272",
			Diamond = "rbxassetid://99820355040923",
			Rainbow = "rbxassetid://106936344235522",
		},
	},
	["Sakura Red Panda Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 750,
		Image = "rbxassetid://87951605126554",
		MutationImages = {
			Gold = "rbxassetid://137774280329374",
			Diamond = "rbxassetid://129931430700157",
			Rainbow = "rbxassetid://100153150173110",
		},
	},
	["Blossom Deer Egg"] = {
		Rarity = "Secret",
		GrowTime = 800,
		Image = "rbxassetid://135088688977814",
		MutationImages = {
			Gold = "rbxassetid://123184558617888",
			Diamond = "rbxassetid://71188063269546",
			Rainbow = "rbxassetid://119900659561813",
		},
	},
	["Sakura Kitsune Egg"] = {
		Rarity = "Eternal",
		GrowTime = 900,
		Image = "rbxassetid://102108832678600",
		MutationImages = {
			Gold = "rbxassetid://87148849480041",
			Diamond = "rbxassetid://97726665731619",
			Rainbow = "rbxassetid://129587290171594",
		},
	},

	--Enchanted Mushroom Forest
	["Mushroom Snail Egg"] = {
		Rarity = "Legendary",
		GrowTime = 600,
		Image = "rbxassetid://111444981127607",
		MutationImages = {
			Gold = "rbxassetid://136089496565816",
			Diamond = "rbxassetid://79431574623280",
			Rainbow = "rbxassetid://139615086033647",
		},
	},
	["GlowCap Frog Egg"] = {
		Rarity = "Mythic",
		GrowTime = 650,
		Image = "rbxassetid://139421355137906",
		MutationImages = {
			Gold = "rbxassetid://119976219242382",
			Diamond = "rbxassetid://106028150081023",
			Rainbow = "rbxassetid://76030090761910",
		},
	},
	["Spore Beetle Egg"] = {
		Rarity = "Mythic",
		GrowTime = 700,
		Image = "rbxassetid://77849671133011",
		MutationImages = {
			Gold = "rbxassetid://134131099627254",
			Diamond = "rbxassetid://133739503810058",
			Rainbow = "rbxassetid://112651672955978",
		},
	},
	["Bluecap Salamander Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 750,
		Image = "rbxassetid://99158458650456",
		MutationImages = {
			Gold = "rbxassetid://122591291676146",
			Diamond = "rbxassetid://134853331650659",
			Rainbow = "rbxassetid://137389893651221",
		},
	},
	["Mushroom Bat Egg"] = {
		Rarity = "Secret",
		GrowTime = 800,
		Image = "rbxassetid://79979132025197",
		MutationImages = {
			Gold = "rbxassetid://91831278842919",
			Diamond = "rbxassetid://87821581873861",
			Rainbow = "rbxassetid://119558176495966",
		},
	},
	["Mushroom Golem Egg"] = {
		Rarity = "Eternal",
		GrowTime = 900,
		Image = "rbxassetid://128624495220873",
		MutationImages = {
			Gold = "rbxassetid://111101412425492",
			Diamond = "rbxassetid://109004625614804",
			Rainbow = "rbxassetid://124171606974702",
		},
	},

	--Stormpeak Highlands
	["Storm Eagle Egg"] = {
		Rarity = "Legendary",
		GrowTime = 600,
		Image = "rbxassetid://101862306714923",
		MutationImages = {
			Gold = "rbxassetid://75936064238494",
			Diamond = "rbxassetid://82164656650299",
			Rainbow = "rbxassetid://112093976039498",
		},
	},
	["Thunder Deer Egg"] = {
		Rarity = "Mythic",
		GrowTime = 650,
		Image = "rbxassetid://74505398966123",
		MutationImages = {
			Gold = "rbxassetid://71745334375175",
			Diamond = "rbxassetid://74862827822378",
			Rainbow = "rbxassetid://124408820753181",
		},
	},
	["Lightining Lizard Egg"] = {
		Rarity = "Mythic",
		GrowTime = 700,
		Image = "rbxassetid://113294739054708",
		MutationImages = {
			Gold = "rbxassetid://90587655948131",
			Diamond = "rbxassetid://140287725081353",
			Rainbow = "rbxassetid://129995091451942",
		},
	},
	["Thunder Bear Egg"] = {
		Rarity = "Cosmic",
		GrowTime = 750,
		Image = "rbxassetid://83309038999623",
		MutationImages = {
			Gold = "rbxassetid://73165794088589",
			Diamond = "rbxassetid://121403002542571",
			Rainbow = "rbxassetid://94783710048299",
		},
	},
	["Cloud Lynx Egg"] = {
		Rarity = "Secret",
		GrowTime = 800,
		Image = "rbxassetid://82783756339650",
		MutationImages = {
			Gold = "rbxassetid://118570650447056",
			Diamond = "rbxassetid://96407555083308",
			Rainbow = "rbxassetid://73854283369284",
		},
	},
	["Storm Griffin Egg"] = {
		Rarity = "Eternal",
		GrowTime = 900,
		Image = "rbxassetid://116979365160433",
		MutationImages = {
			Gold = "rbxassetid://127896256990268",
			Diamond = "rbxassetid://98266528270482",
			Rainbow = "rbxassetid://94726476431942",
		},
	}
}

-- Spawn weights per area (relative - see GetRandomEgg). Listed common -> rarest;
-- a rarer egg always hatches a pet that earns more (AnimalsConfig), and from
-- WildWoods on the last one is the area's Secret at 0.05. Eternal eggs sit in
-- their area's pool at Chance 0 - they never roll, EternalEggService places
-- them - so the AnimalIndex still lists them under their biome.
EggsConfig.EggsPerArea = {
	GreenFields = {
		{ Name = "Chicken Egg", Chance = 1 },
		{ Name = "Pipi Avocado Egg", Chance = 0.8 },
		{ Name = "Pipi Kiwi Egg", Chance = 0.6 },
		{ Name = "CapyBara Egg", Chance = 0.5 },
		{ Name = "Raccoon Egg", Chance = 0.4 },
		{ Name = "Wolf Egg", Chance = 0.2 },
	},

	WetLands = {
		{ Name = "Goose Egg", Chance = 1 },
		{ Name = "Bombardino Crocodilo Egg", Chance = 0.8 },
		{ Name = "Bombombini Gusini Egg", Chance = 0.6 },
		{ Name = "Ruota Rana Egg", Chance = 0.5 },
		{ Name = "Turtle Egg", Chance = 0.4 },
		{ Name = "Frog Egg", Chance = 0.2 },
	},

	SandLands = {
		{ Name = "Camel Egg", Chance = 1 },
		{ Name = "Elephant Egg", Chance = 0.8 },
		{ Name = "Fragilo Camilo Egg", Chance = 0.6 },
		{ Name = "Spider Egg", Chance = 0.5 },
		{ Name = "Lirili Larila Egg", Chance = 0.4 },
		{ Name = "Scorpion Egg", Chance = 0.2 },
	},

	WildWoods = {
		{ Name = "Orangutini Ananasini Egg", Chance = 1 },
		{ Name = "Udin Din Din Dun Egg", Chance = 0.8 },
		{ Name = "Pandaccini Bananini Egg", Chance = 0.6 },
		{ Name = "Chimpanzini Bananini Egg", Chance = 0.4 },
		{ Name = "Big Foot Egg", Chance = 0.3 },
		{ Name = "Tiger Egg", Chance = 0.05 },
	},

	FrozenLands = {
		{ Name = "Frozen Tiger Egg", Chance = 1 },
		{ Name = "Polar Bear Egg", Chance = 0.8 },
		{ Name = "Penguin Egg", Chance = 0.6 },
		{ Name = "Frozen Scorpion Egg", Chance = 0.4 },
		{ Name = "Mammoth Egg", Chance = 0.3 },
		{ Name = "Yeti Egg", Chance = 0.05 },
	},

	LavaLands = {
		{ Name = "Lava Frog Egg", Chance = 1 },
		{ Name = "Lava Tiger Egg", Chance = 0.8 },
		{ Name = "Lava Spider Egg", Chance = 0.6 },
		{ Name = "Lava Scorpion Egg", Chance = 0.4 },
		{ Name = "Lava Mammoth Egg", Chance = 0.3 },
		{ Name = "Lava Turtle Egg", Chance = 0.05 },
	},

	OceanDepths = {
		{ Name = "PufferFish Egg", Chance = 1 },
		{ Name = "Trippi Troppie Egg", Chance = 0.8 },
		{ Name = "Bananita Dolphinita Egg", Chance = 0.6 },
		{ Name = "Tralalero Tralala Egg", Chance = 0.4 },
		{ Name = "MantaRay Egg", Chance = 0.05 },
		{ Name = "Kraken Egg", Chance = 0 },
	},

	AncientLands = {
		{ Name = "Dodo Egg", Chance = 1 },
		{ Name = "Nuclearo Dinossauro Egg", Chance = 0.8 },
		{ Name = "Pterodactyl Egg", Chance = 0.6 },
		{ Name = "Stegosaurus Egg", Chance = 0.4 },
		{ Name = "Triceratops Egg", Chance = 0.05 },
		{ Name = "T-Rex Egg", Chance = 0 },
	},

	CosmicLands = {
		{ Name = "Meteor Axolotl Egg", Chance = 1},
		{ Name = "Nebula Owl Egg", Chance = 0.8},
		{ Name = "Moon Rabbit Egg", Chance = 0.6},
		{ Name = "Comet Fox Egg", Chance = 0.4},
		{ Name = "Star Whale Egg", Chance = 0.05},
		{ Name = "Saturn Turtle Egg", Chance = 0},
	},
	CherryBlossom = {
		{ Name = "Spring Hedgehog Egg", Chance = 1},
		{ Name = "Cherry Crane Egg", Chance = 0.8},
		{ Name = "Petal Moth Egg", Chance = 0.6},
		{ Name = "Sakura Red Panda Egg", Chance = 0.4},
		{ Name = "Blossom Deer Egg", Chance = 0.05},
		{ Name = "Sakura Kitsune Egg", Chance = 0},
	},
	["Enchanted Mushroom Forest"] = {
		{ Name = "Mushroom Snail Egg", Chance = 1},
		{ Name = "GlowCap Frog Egg", Chance = 0.8},
		{ Name = "Spore Beetle Egg", Chance = 0.6},
		{ Name = "Bluecap Salamander Egg", Chance = 0.4},
		{ Name = "Mushroom Bat Egg", Chance = 0.05},
		{ Name = "Mushroom Golem Egg", Chance = 0},
	},
	["Stormpeak Highlands"] = {
		{ Name = "Storm Eagle Egg", Chance = 1},
		{ Name = "Thunder Deer Egg", Chance = 0.8},
		{ Name = "Lightining Lizard Egg", Chance = 0.6},
		{ Name = "Thunder Bear Egg", Chance = 0.4},
		{ Name = "Cloud Lynx Egg", Chance = 0.05},
		{ Name = "Storm Griffin Egg", Chance = 0},
	}
}

-- Order matters: closest-to-spawn area first. Drives AreaEggsService.GetAreaAtPosition's
-- boundary walk (workspace.Functional.AreaEndAt) - must mirror the real world layout.
EggsConfig.AreaOrder = { "GreenFields", "WetLands", "SandLands", "WildWoods", "FrozenLands", "LavaLands", "OceanDepths", "AncientLands", "CosmicLands", "CherryBlossom", "Enchanted Mushroom Forest", "Stormpeak Highlands" }

-- Shared global scale-roll curve every egg's scale is rolled directly on - one
-- difficulty curve and one luck knob for every egg, no per-egg range to tune.
-- Every rarity, commonest first (the Index's tabs, the daily deal's pool).
EggsConfig.RARITY_ORDER = { "Common", "UnCommon", "Rare", "Epic", "Legendary", "Mythic", "Secret", "Cosmic", "Eternal" }

-- A rarity's place in RARITY_ORDER (1 = Common), or 0 for an unknown one.
function EggsConfig.RarityRank(rarity: string?): number
	return rarity and table.find(EggsConfig.RARITY_ORDER, rarity) or 0
end

EggsConfig.GLOBAL_SCALE_MIN = 1
EggsConfig.GLOBAL_SCALE_MAX = 100

-- Chance of climbing to the next whole-unit step before finally settling on a
-- value, at 1x luck. Lower = harder to reach high rolls even before luck.
EggsConfig.SCALE_ROLL_BASE_CONTINUE_CHANCE = 0.5

-- Dampens how fast a luck multiplier raises the per-step continue chance
-- (applied to luckMultiplier as an exponent before it scales the odds) - lower
-- means luck needs much bigger multipliers to approach a guaranteed climb.
EggsConfig.SCALE_ROLL_LUCK_EXPONENT = 0.5

-- How much bigger a nest's visible horizontal size is than the egg it holds
EggsConfig.NEST_SCALE_MULTIPLIER = 1.25

-- Fraction of picked EggScale a "not yet grown" egg visually renders at -
-- nest, dropped, carried, backpack Tool, and freshly-placed-in-base all start
-- here; only a placed egg growing in a base climbs from this up to 1.0 (see
-- GrowingEggsConfig).
EggsConfig.BABY_SCALE_FRACTION = 0.4

-- How many nests each workspace.Functional.EggsAreas part gets
EggsConfig.EggsInEachArea = 5

-- Gap (studs) left between two touching nests' footprints - every egg is placed
-- touching another egg by this much, so the group always reads as one cluster
EggsConfig.EGG_PLACEMENT_PADDING = 0.5

-- How many times we retry a random anchor/angle before giving up and skipping the egg
EggsConfig.EGG_PLACEMENT_MAX_ATTEMPTS = 20

-- How many nests get destroyed / spawned per frame during a full nest reset.
EggsConfig.NEST_RESET_BATCH_SIZE = 1

-- Highlight put on map eggs of these rarities so they can be spotted from far
-- away - also the colour of the rarity word in the spawn chat message.
EggsConfig.RARITY_HIGHLIGHT_COLORS = {
	Secret = Color3.new(0, 0, 0),
	Eternal = Color3.fromRGB(255, 105, 180),
}
EggsConfig.SECRET_HIGHLIGHT_FILL_TRANSPARENCY = 0.5
EggsConfig.SECRET_HIGHLIGHT_OUTLINE_TRANSPARENCY = 0

-- Carrying
EggsConfig.CARRY_PROMPT_ACTION_TEXT = "Carry"
EggsConfig.CARRY_PROMPT_HOLD_DURATION = 0.1
EggsConfig.CARRY_PROMPT_MAX_DISTANCE = 8
-- Centre of the carried-egg grid, relative to the rig's HumanoidRootPart. With
-- one egg on board that is exactly where it sits; past that, EggCarryConfig's
-- Columns/Pitch spread the slots around this point (CarryEggsService.SlotCFrame).
EggsConfig.CARRY_OFFSET = Vector3.new(0, 3, -3)
EggsConfig.DropOffset = 3 -- how much studs away the egg will be from player
-- Sideways step per egg when a whole load is dropped at once, so they land in a
-- line instead of all on the same stud.
EggsConfig.DropSpread = 4

-- Climbs GLOBAL_SCALE_MIN..GLOBAL_SCALE_MAX one whole-unit step at a time - each
-- step has a chance to keep climbing before finally picking a continuous value
-- inside wherever it stopped, so higher rolls are geometrically rarer than lower
-- ones. luckMultiplier (optional, defaults to no bonus) raises the per-step
-- continue chance via an odds multiplier, so it can never mathematically exceed
-- 100% no matter how large the multiplier is.
function EggsConfig.RollGlobalScalePercent(luckMultiplier: number?): number
	local continueChance = EggsConfig.SCALE_ROLL_BASE_CONTINUE_CHANCE
	if luckMultiplier and luckMultiplier ~= 1 then
		local odds = continueChance / (1 - continueChance)
		local luckedOdds = odds * (luckMultiplier ^ EggsConfig.SCALE_ROLL_LUCK_EXPONENT)
		continueChance = luckedOdds / (1 + luckedOdds)
	end

	local min, max = EggsConfig.GLOBAL_SCALE_MIN, EggsConfig.GLOBAL_SCALE_MAX
	local currentUpper = min + 1
	while currentUpper < max and math.random() < continueChance do
		currentUpper += 1
	end

	return min + math.random() * (currentUpper - min)
end

-- How many of an area's lowest-weight eggs a rareOdds boost applies to.
EggsConfig.RARE_ODDS_EGG_COUNT = 2

-- The `count` eggs with the lowest spawn weight in an area's pool, rarest
-- first - what "rare odds" rewards boost, and what their card shows.
function EggsConfig.GetRarestEggs(area: string, count: number): { string }
	local pool = EggsConfig.EggsPerArea[area]
	if not pool then
		return {}
	end
	-- Zero-chance entries (Eternal eggs) can't roll, so no odds boost or card
	-- should ever point at them.
	local sorted = {}
	for _, entry in pool do
		if entry.Chance > 0 then
			table.insert(sorted, entry)
		end
	end
	table.sort(sorted, function(a, b)
		return a.Chance < b.Chance
	end)
	local names = {}
	for i = 1, math.min(count, #sorted) do
		table.insert(names, sorted[i].Name)
	end
	return names
end

-- Chance values are relative weights, not independent probabilities - an egg
-- with Chance = 1 isn't picked every time, it's picked proportionally to its
-- share of the pool's total weight (e.g. GreenFields' 1/0.8/0.6 weights give
-- Chicken/Avocado/Kiwi eggs roughly 42%/33%/25% each). The roll has to be
-- scaled by that total, not left in [0, 1), or the first entry alone can
-- exceed the roll's range and get picked every single time.
--
-- rareOdds (optional, 1 = none) multiplies the weight of the area's
-- RARE_ODDS_EGG_COUNT rarest eggs - the "lucky" daily/playtime rewards.
function EggsConfig.GetRandomEgg(area: string, luckMultiplier: number?, rareOdds: number?): (string, number)
	local pool = EggsConfig.EggsPerArea[area]
	assert(pool, `No egg pool configured for area "{area}"`)

	local boosted = if rareOdds and rareOdds ~= 1 then EggsConfig.GetRarestEggs(area, EggsConfig.RARE_ODDS_EGG_COUNT) else {}
	local function weightOf(entry): number
		return if table.find(boosted, entry.Name) then entry.Chance * (rareOdds :: number) else entry.Chance
	end

	local totalWeight = 0
	for _, entry in pool do
		totalWeight += weightOf(entry)
	end

	local roll = math.random() * totalWeight
	local cumulative = 0
	for _, entry in pool do
		cumulative += weightOf(entry)
		if roll <= cumulative then
			local chosenScale = EggsConfig.RollGlobalScalePercent(luckMultiplier)
			--print(`Chosen scale {chosenScale}`)
			return entry.Name, chosenScale
		end
	end

	local fallback = pool[#pool]
	local chosenScale = EggsConfig.RollGlobalScalePercent(luckMultiplier)
	--print(`Chosen scale {chosenScale}`)
	return fallback.Name, chosenScale
end

-- Eternal eggs never roll in a nest - one is placed at the start of every Nth
-- morning, N = this / NestResetConfig.RESET_INTERVAL (see EternalEggService).
EggsConfig.ETERNAL_RARITY = "Eternal"
EggsConfig.SECONDS_BETWEEN_ETERNAL_SPAWNS = 15 * 60

-- Every Eternal egg with the area whose EggsPerArea pool lists it - where
-- EternalEggService puts it.
function EggsConfig.GetEternalEggs(): { { Name: string, Area: string } }
	local eternalEggs = {}
	for area, pool in EggsConfig.EggsPerArea do
		for _, entry in pool do
			local egg = EggsConfig.Eggs[entry.Name]
			if egg and egg.Rarity == EggsConfig.ETERNAL_RARITY then
				table.insert(eternalEggs, { Name = entry.Name, Area = area })
			end
		end
	end
	return eternalEggs
end

function EggsConfig.GetEggRarity(eggName: string): string | nil
	for _eggName , eggData in pairs(EggsConfig.Eggs) do
		if eggName == _eggName then 
			return eggData.Rarity
		end
	end
	warn(`egg {eggName} not found`)
end

-- The card icon for an egg with this mutation (nil for a normal one).
function EggsConfig.GetEggImage(eggName: string?, mutation: string?): string
	local egg = eggName and EggsConfig.Eggs[eggName]
	if not egg then
		return ""
	end
	return (mutation and egg.MutationImages and egg.MutationImages[mutation]) or egg.Image
end

return EggsConfig
