-- Varuz_Forever: tips for the fight report, per boss and ability (this
-- season's raid and Mythic+ dungeons). Paraphrased from the Method, wow.gg
-- and Sidestreet Sloots guides (December 2026); a few are inferred from the
-- ability alone. The report matches on the name of the spell that hit, so
-- abilities without an entry fall back to a tip for the kind of mechanic.
-- c: avoid, frontal, soak, spread, stack, wave, adds, kick, dispel, tank,
--    cd (healing / defensive cooldown), knock, debuff, position

local ADDON, ns = ...

local KIND = {
	avoid = { "Avoid", "Move the moment it's telegraphed, and stand where you won't have to move far." },
	frontal = { "Frontal", "Only the tank stands in front. Watch the cast bar and step to the side early." },
	soak = { "Soak", "Assign soakers before the pull. Too few soakers means each one takes more." },
	spread = { "Spread", "Spread to your spot before it goes off: overlapping doubles the damage." },
	stack = { "Stack", "Stack tight on one marker so the damage is split between everyone." },
	wave = { "Waves", "Find the gap early and go through it, rather than running along the wave." },
	adds = { "Adds", "Swap to adds as they spawn: the damage they do grows the longer they live." },
	kick = { "Kick", "Set a kick order. A missed kick shows up as group damage." },
	dispel = { "Dispel", "Dispel as soon as it's applied, or move first if dispelling leaves something behind." },
	tank = { "Tank", "Tanks: swap on stacks and keep the boss facing away from the group." },
	cd = { "Cooldowns", "Plan healing cooldowns and personal defensives for this cast." },
	knock = { "Knockback", "Stand with your back to safety, or use a knockback immunity." },
	debuff = { "Debuff", "If you get it, leave the group before it expires and don't drop it on others." },
	position = { "Positioning", "Get to your spot early. Late movement is what gets people hit." },
}

-- [boss] = { focus = what groups most often lose the fight to, [ability] = { kind, tip } }
local TIPS = {
	-- The Venomous Abyss
	["Nek'zali the Soulcoiler"] = {
		focus = "Adds that reach the Well snowball the fight: kill every Amani early and keep Ritual Burn at zero.",
		["Essence Rend"] = { "dispel", "Walk to the edge before you're dispelled, so the puddle it leaves is out of the way." },
		["Restless Amani"] = { "adds", "Break each Amani's shield and kill it before it reaches the Soulcoil Well." },
		["Hungering Pyre"] = { "soak", "Melee group-soak the Pyre; everyone else dodges the flame circles." },
		["Slithering Flame"] = { "avoid", "Non-soakers: step out of the flame circles while melee soak the Pyre." },
		["Possession Barrage"] = { "position", "The tank pulls the boss far away; nobody stands on the line between them." },
		["Residual Toll"] = { "cd", "Heal through the lingering damage, and stay out of anything it leaves on the ground." },
		["Soulcoil Ignition"] = { "cd", "Pre-cast healing cooldowns, dodge the echo circles, and go in with no Ritual Burn stacks." },
		["Ritual Burn"] = { "debuff", "Every add that reaches the Well adds a stack: protect the Well and the stacks never start." },
		["Hollowing Strikes"] = { "tank", "Swap at 5-6 stacks, before the healing reduction bites." },
		["Anguished Echo"] = { "avoid", "Dodge the echo circles during Soulcoil Ignition." },
	},
	["Entombed Sentinels"] = {
		focus = "Keep the golems 40+ yards apart at even health, and kill the venom slime at once.",
		["Venom Coagulation"] = { "adds", "Kill the venom slime straight away: it pulses group damage while it lives." },
		["Unstable Miasma"] = { "soak", "Group-soak the marked player's burst, then spread so the lingering stacks don't overlap." },
		["Clinging Murk"] = { "spread", "Spread after the Miasma soak so these stacks don't overlap." },
		["Toxic Droplets"] = { "soak", "Pop the droplets before they explode: one or two each, never all on one player." },
	},
	["The Lost Explorers"] = {
		focus = "Never let all three explorers sit within 30 yards of each other.",
		["Explosive Surprise"] = { "position", "Carry your bomb to the edge, away from the mushrooms, before it goes off." },
		["Mushroom Toss"] = { "avoid", "Watch where the mushrooms land and step clear before they hit." },
	},
	["Vashnik the Malignant"] = {
		focus = "Leaked venoms and messy infection timing: kill every venom on spawn and keep the rotation steady.",
		["Malignant Catalyst"] = { "soak", "Every bile impact needs someone in it, but don't pile the whole raid onto one." },
		["Catalytic Bile"] = { "soak", "Every impact needs at least one player in range; spread the soakers out." },
		["Plague Froth"] = { "spread", "Spread away from the raid if you have it, and step off the plus-shaped wave lines." },
		["Plague Wave"] = { "wave", "Step off the plus-shaped lines before they fire." },
		["Stygian Burst"] = { "spread", "Infected players spread so each burst only hits a few people." },
	},
	["Sszorak"] = {
		focus = "Cyst placement and tight stacking in the intermission decide this fight.",
		["Raging Crosswinds"] = { "knock", "Aim your arrow at another marked player so you collide and both land safely." },
		["Venomous Surge"] = { "spread", "Run out and drop your cyst on the marker opposite the active wind tunnel." },
		["Howling Maelstrom"] = { "knock", "Stack in the middle and let the wind carry you into the cyst to bounce back." },
	},
	["The Twin Fangs"] = {
		focus = "Eternal Venom is a budget: kill both serpents together and set the Feast soak groups before the pull.",
		["Surge"] = { "wave", "Get out of its path: every hit adds Eternal Venom you'll pay for later." },
		["Stir the Depths"] = { "wave", "Weave through the green waves; the pulse is unavoidable, the waves aren't." },
		["Coiling Ichor"] = { "position", "If targeted, walk to the edge and drop your pool away from the others." },
		["Ravenous Feast"] = { "soak", "Three soak groups of 7+, nobody soaks twice: each soak removes a venom stack." },
		["Beckon Progeny"] = { "adds", "Kill the summoned progeny quickly and dodge what they spit." },
		["Barrage"] = { "spread", "Spread out so the projectiles don't land on more than one player." },
		["Eternal Venom"] = { "debuff", "Every avoidable hit adds a stack: dodge the waves and use the Feast soaks to clear them." },
	},
	["The Coiled Altar"] = {
		focus = "Stay stacked behind the boss and get the Spiritcackle and Eternal Nightfall interrupts right.",
		["Eternal Nightfall"] = { "kick", "Break the Twilight Veil shield first, then interrupt before the cast lands." },
		["Guillotine"] = { "soak", "At least five per soak, two groups alternating, gate out after each one." },
		["Grim Guillotine"] = { "soak", "Same five-soaker rule in the last phase; it also leaves a healing absorb." },
		["Gloombomb"] = { "spread", "Leave the group before it detonates, then pick up the fragments within 15 seconds." },
		["Deathmarch"] = { "position", "Break the shields and grip the marched players before they reach the edge." },
		["Dreadmarch"] = { "position", "Break the shields and grip the marched players before they reach the edge." },
		["Spiritcackle"] = { "kick", "Kick Wail of Terror late (each kick blinks the add) and kill it before full energy." },
		["Wail of Terror"] = { "kick", "Interrupt it every time; kill the Spiritcackle before it reaches full energy." },
		["Axegrinder"] = { "avoid", "Dodge the spinning axes: they roam for a full minute." },
		["Toxic Deluge"] = { "position", "Carry the venom orbs to the middle pile without stacking on each other." },
		["Fangs of the Coiled Altar"] = { "cd", "Pre-cast raid healing for the 8-second channel and leave the poisoned ground." },
		["Noxious Ground"] = { "avoid", "Leave the poisoned ground straight away." },
		["Defilement of the Crucible"] = { "cd", "Have raid cooldowns ready and stay out of the defiled ground: it absorbs healing." },
		["Defilement of the Coiled Altar"] = { "cd", "Have raid cooldowns ready and stay out of the defiled ground: it absorbs healing." },
		["Defiled Ground"] = { "avoid", "Stay out: it soaks up the healing you receive." },
	},
	["Ula'Tek"] = {
		focus = "Hold medium range for Circling Prey and save damage cooldowns for when the Venomous Heart is exposed.",
		["Caustic Waves"] = { "wave", "Stay out of the venom waves; a wave that reaches the eggs hatches vipers." },
		["Call of the Serpent"] = { "adds", "Kill the brood that drops from the ceiling quickly." },
		["Spectral Coils"] = { "stack", "Stack under the coils so the impact is split." },
		["Rage of the Shackled"] = { "cd", "Use every damage cooldown while the Heart is exposed, and heal through the ticks." },
		["Circling Prey"] = { "position", "Hold medium range, inside 13 yards: anyone further out takes damage." },
		["Serpent's Bite"] = { "tank", "Tank away from the raid and swap on stacks." },
		["Gore Rattle"] = { "avoid", "Watch for the telegraph and get out of the marked area." },
		["Mephitic Thrash"] = { "tank", "Tanks trade on stacks and point the cone away from the raid." },
		["Virulent Spit"] = { "spread", "If targeted, spread and aim the spit away from the group." },
		["Fury Unleashed"] = { "cd", "A damage spike: line up healing cooldowns and burn the boss." },
		["Toxic Incubation"] = { "adds", "Kill the incubating eggs before they hatch." },
	},
	-- Mythic+ dungeons
	["Rav'i"] = {
		focus = "Soak every pool during Ssscavenging and spread loosely for Triple Shot.",
		["Ssscavenging"] = { "soak", "Soak every Messy Eater pool and use the pool damage to break the shield fast." },
		["Messy Eater"] = { "soak", "Soak the pools: they're what breaks the shield." },
		["Triple Shot"] = { "spread", "Spread loosely so it doesn't cleave others; use a defensive if it overlaps." },
		["Regurgitate"] = { "wave", "Step out of the waves; dispel the disease from anyone who gets hit." },
		["Ravenous Stomp"] = { "cd", "Top everyone off before it lands." },
	},
	["The Writhing Coil"] = {
		focus = "Interrupt every Toxic Atrophy (three in a row) and break the Death Rattle tethers at once.",
		["Vindictive Onslaught"] = { "wave", "Step out of the charge line and keep the Venom Jet aimed away from the group." },
		["Burrowing Charge"] = { "avoid", "Step out of the charge line." },
		["Venom Jet"] = { "frontal", "Aim the jet away from the group." },
		["Death Rattle"] = { "adds", "Break your tether by moving, then stack the Writhes and crowd-control them." },
		["Assimilation"] = { "adds", "Kill the adds and interrupt their casts so the boss can't absorb them." },
		["Toxic Atrophy"] = { "kick", "Interrupt every cast: it comes three times back to back, and the Writhes cast it too." },
	},
	["Zul'jan"] = {
		focus = "Soak all four Ritual beams and clear venom stacks in Boneslicer.",
		["Ritual of the Fang"] = { "soak", "Soak all four beams aimed at the boss; healing cooldowns if it gets heavy." },
		["Boneslicer"] = { "soak", "Stand in one Boneslicer to clear up to eight venom stacks." },
		["Axegrinder"] = { "avoid", "Avoid the three spinning axes bouncing around the room." },
	},
	["The Hoardmonger"] = {
		focus = "Grab every mushroom in time and dispel the spores.",
		["Spoiled Supplies"] = { "soak", "Spread the mushroom soakers, dispel the spores, and grab each before 12 seconds." },
		["Earthshatter Slam"] = { "frontal", "Step out of the impact when targeted; bone piles make it wider." },
		["Ravenous Bellow"] = { "cd", "Healers get ready for the group damage; the meat pile adds a knockback." },
	},
	["Sentinel of Winter"] = {
		focus = "Bait the tornadoes together and take each Rimeshatter soak with one player.",
		["Glacial Torment"] = { "dispel", "Dispel quickly and focus healing on anyone who can't be dispelled." },
		["Raging Squall"] = { "stack", "Stack to bait the tornadoes into one spot, then rotate around the room." },
		["Shattering Frostspike"] = { "avoid", "Avoid the circles, kill the adds, one player per Rimeshatter soak." },
		["Frozen Tempest"] = { "cd", "Healers brace for the ticks; park the boss near a snow pile to stop the pushback." },
	},
	["Nalorakk"] = {
		focus = "Keep the echoes grouped and make a wall around Nalorakk for Fury of the War God.",
		["Echoing Maul"] = { "position", "Drop echoes in one area next to the others, without cleaving allies." },
		["Fury of the War God"] = { "position", "Form a wall around Nalorakk in the middle to block the charging echoes." },
	},
	["Kystia Manaheart"] = {
		focus = "Interrupt or crowd-control every Mirror Image.",
		["Mirror Images"] = { "adds", "Interrupt or crowd-control each of the five images as they spawn." },
		["Fel Spray"] = { "frontal", "Tank faces Nibbles away; step out of the rotating spray." },
		["Fel Nova"] = { "avoid", "Step out of the nova when it fires." },
	},
	["Zaen Bladesorrow"] = {
		focus = "Everyone hides behind their own barrel for Murder in a Row.",
		["Fire Bomb"] = { "adds", "If targeted, cleave the freight to remove its group damage." },
		["Same-Day Delivery"] = { "avoid", "Avoid the barrels it drops around the arena." },
		["Murder in a Row"] = { "position", "Hide behind your own barrel to avoid the bleed." },
		["Killing Spree"] = { "cd", "Healers prepare for the channel, especially with freight in the room." },
	},
	["Xathuux the Annihilator"] = {
		focus = "The tank kites Demonic Rage along the edge; DPS swap to the axe fast.",
		["Demonic Rage"] = { "avoid", "Tank kites along the edge using under half the room; stay out of the trail." },
		["Axe Toss"] = { "position", "If targeted, stand beside the boss so the axe lands in reach." },
	},
	["Lithiel Cinderfury"] = {
		focus = "Interrupt the Wild Imps and cleave the adds before Malefic Wave reaches them.",
		["Fingers of Gul'dan"] = { "spread", "Spread with the circles touching, then interrupt the imps' Felfire Burst." },
		["Felfire Burst"] = { "kick", "Interrupt the Wild Imps." },
		["Summon Vilefiend"] = { "tank", "The tank picks up the Vilefiend." },
		["Malefic Wave"] = { "wave", "Kill adds before the wave reaches them; take the gateway only when its far end is safe." },
	},
	["Lightblossom Trinity"] = {
		focus = "Soak the beam circles immediately.",
		["Lightblossom Beam"] = { "soak", "Tank plus two players step into the circles at once." },
		["Lightsower Dash"] = { "avoid", "Stay off the line through the three loam circles." },
	},
	["Ikuzz the Light Hunter"] = {
		focus = "Kite the fixate over roots and don't get pushed into them.",
		["Verdant Stomp"] = { "position", "Don't get pushed into roots; group near the boss so new roots get cleaved." },
		["Thorncaller Roar"] = { "cd", "Healers brace for the pulses; everyone avoids the roots." },
		["Bloodthirsty Gaze"] = { "position", "Run from the fixate and drag it over roots to destroy them." },
		["Bloodthorn Roots"] = { "avoid", "Stay out of the roots." },
	},
	["Lightwarden Ruia"] = {
		focus = "Group the Lightfire debuffs and keep Warden's Wrath interrupted.",
		["Lightfire"] = { "stack", "The three debuffed players stack so the tornadoes are easy to dodge." },
		["Lightfall"] = { "avoid", "Avoid the circles and keep kicking Warden's Wrath." },
		["Warden's Wrath"] = { "kick", "Interrupt every cast." },
		["Pulverizing Strikes"] = { "spread", "If targeted, move so the frontal doesn't cleave anyone else." },
	},
	["Ziekket"] = {
		focus = "Kill the Lightblooms fast and soak the orbs before they reach the boss.",
		["Awaken Lightbloom"] = { "adds", "Cleave the Lightblooms quickly; kick or stop them to limit Lightspore Shot." },
		["Lightbeam"] = { "position", "Aim the beam at dead adds near the edge so puddles land out of the way." },
		["Concentrated Lightbeam"] = { "position", "Aim it at dead adds near the edge." },
		["Lightbloom's Essence"] = { "soak", "Soak the orbs before they reach the boss, sharing them out." },
	},
	["Taz'Rah"] = {
		focus = "Keep the shades clumped and keep rotating to dodge the orbs.",
		["Black Hole"] = { "avoid", "Stay out of the pull and clear of its puddles." },
		["Umbral Rupture"] = { "avoid", "Clump the shades so puddles group up, then rotate to dodge the orbs." },
		["Nether Dash"] = { "spread", "Spread loosely near the edge so the lines don't cleave others." },
	},
	["Atroxus"] = {
		focus = "Kill the Toxic Creeper fast and stay close for the breath.",
		["Noxious Breath"] = { "frontal", "Stay close to the boss so the frontal is easy to step out of." },
		["Poison Splash"] = { "avoid", "Heal through it and stay out of the puddles." },
		["Monstrous Roar"] = { "adds", "Swap to the Toxic Creeper and kill it fast." },
		["Provoke Creeper"] = { "tank", "Kite the fixating Creeper: each melee hit stacks its bite." },
	},
	["Charonus"] = {
		focus = "Kite the orbs into singularities and stay clear of the cascade.",
		["Cosmic Crash"] = { "spread", "Spread loosely so the circles don't overlap." },
		["Unstable Singularity"] = { "avoid", "Don't get pulled into the singularities." },
		["Void Cascade"] = { "wave", "Run away from the boss to dodge the projectiles." },
		["Gravitic Orbs"] = { "position", "Kite the fixating orbs into a singularity to destroy both." },
		["Dark Waves"] = { "frontal", "Tank uses a defensive and points it away." },
	},
	["The Golden Serpent"] = {
		focus = "Keep the floor clear and slow the gold blobs.",
		["Spit Gold"] = { "position", "Drop puddles next to the old ones so the arena stays clear." },
		["Lucre's Call"] = { "adds", "Cleave and slow the gold blobs before they reach the boss." },
		["Serpentine Gust"] = { "cd", "Group defensives or healing cooldowns for the channel." },
		["Serpentine"] = { "cd", "Group defensives or healing cooldowns for the channel." },
	},
	["Mchimba the Embalmer"] = {
		focus = "Find the entombed player quickly and keep fire away from the sarcophagi.",
		["Burn Corruption"] = { "position", "Drop fire away from the boss and the sarcophagi." },
		["Drain Fluids"] = { "avoid", "Avoid the circles; defensive or combat drop if it's on you." },
		["Entomb"] = { "debuff", "Spread to find the right sarcophagus and free your teammate fast." },
		["Awakening Slam"] = { "cd", "Top everyone off, then cleave the two mummies." },
	},
	["The Council of Tribes"] = {
		focus = "Interrupt Poison Nova and kill the totems in order.",
		["Barrel Through"] = { "stack", "Group up in a safe spot for the soak." },
		["Whirling Axes"] = { "avoid", "Avoid the first hit and the spinning axes." },
		["Severing Axe"] = { "dispel", "Cleanse the bleed or use a defensive; heal into the target." },
		["Poison Nova"] = { "kick", "Interrupt it every time." },
		["Totems"] = { "adds", "Kill totems Explosive, then Thundering, then Torrent." },
	},
	["Dazar, the First King"] = {
		focus = "Spread for Aerial Smash and pre-heal the big hits.",
		["Aerial Smash"] = { "spread", "Spread so the two targets don't cleave others." },
		["Quaking Leap"] = { "cd", "Healers prepare; the furthest target can combat drop to cancel it." },
		["Gilded Destruction"] = { "cd", "Pre-heal it, and tanks face the boss away." },
		["Deadly Roar"] = { "kick", "Keep it interrupted." },
		["Deathly Roar"] = { "kick", "Keep it interrupted." },
	},
	["Melidrussa Chillworn"] = {
		focus = "Drop Chillstorm away from the group.",
		["Chillstorm"] = { "position", "Drop it away from the group, then heal or defensive through the pull-in." },
		["Hailburst"] = { "stack", "Stay grouped to bait the ice into one spot, then rotate." },
	},
	["Kokia Blazehoof"] = {
		focus = "Bait boulders away and move out for Blazebinding.",
		["Molten Boulder"] = { "avoid", "Bait boulders away from your path; they burst on terrain." },
		["Ritual of Blazebinding"] = { "adds", "Move to open space if targeted, then kill the Firestorm." },
	},
	["Kyrakka and Erkhart Stormvein"] = {
		focus = "Place the spit puddles with the wind and stop casting for Cloudburst.",
		["Inferno Spit"] = { "position", "Step away from the group so the puddles land out of the way." },
		["Roaring Firebreath"] = { "frontal", "Step out when Kyrakka lands near you." },
		["Winds of Change"] = { "position", "Follow the wind order and drop puddles where they'll be pushed away." },
		["Interrupting Cloudburst"] = { "kick", "Stop casting before it finishes." },
	},
	["Adderis and Aspix"] = {
		focus = "Collapse into melee to split the soak after Gale Force.",
		["Thunder and Lightning"] = { "soak", "Collapse into melee after the knockback to split the soak." },
		["Tempest Winds"] = { "position", "Debuffed players leave the group and drop their puddles out of the way." },
		["Gale Force"] = { "knock", "Spread loosely on the lines; use walls against the knockback." },
	},
	["Merektha"] = {
		focus = "Kill the snakes fast and stack to break Knot of Snakes together.",
		["Burrow"] = { "adds", "Kill the vipers and serpent while dodging the stunning charges." },
		["Knot of Snakes"] = { "stack", "Stack in melee so one area stun frees both targets." },
		["Thunderspit"] = { "position", "Drop circles at the edge and use a defensive for the damage over time." },
		["Hatch"] = { "adds", "Kill the hatchlings fast and interrupt their spit." },
		["Serpent Storm"] = { "cd", "Healers prepare for the storm; keep the floor clear." },
	},
	["Galvazzt"] = {
		focus = "Stand between the spires and the boss.",
		["Induction"] = { "avoid", "Tanks move the boss off the puddles." },
		["Lightning Spire"] = { "position", "A non-tank stands between each spire set and the boss." },
	},
	["Avatar of Sethraliss"] = {
		focus = "Share the corruption soaks.",
		["Defiling Taint"] = { "debuff", "Share the soaks so nobody stacks it; defensive if it lingers." },
	},
}

local function norm(s) return s and s:lower():gsub("[^%a]", "") or "" end
local byBoss, byName = {}, {}
for boss, list in pairs(TIPS) do
	local b = {}
	for name, t in pairs(list) do
		if name ~= "focus" then
			local e = { kind = t[1], tip = t[2], boss = boss, name = name }
			b[norm(name)] = e
			byName[norm(name)] = byName[norm(name)] or e
		end
	end
	byBoss[norm(boss)] = { focus = list.focus, spells = b, name = boss }
end
byBoss["ravi"] = byBoss["ravi"] or byBoss[norm("Rav'i")]

-- boss: an encounter name, "(Mythic)" and the like allowed
local function bossOf(name)
	if not name then return nil end
	return byBoss[norm((name:gsub("%s*%b()", "")))]
end

ns.FightTips = {
	KIND = KIND,
	Boss = bossOf,
	-- the tip for a spell hit on this boss: { kind, tip, name } or nil
	Spell = function(bossName, spell)
		local b = bossOf(bossName)
		local k = norm(spell)
		return (b and b.spells[k]) or byName[k]
	end,
	Kind = function(kind) local k = KIND[kind] return k and k[1], k and k[2] end,
}
