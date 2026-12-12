printl("Robot Transformer Enabled")

::CONST <- getconsttable()
::ROOT <- getroottable()

// Classes Folding
foreach( _class in [ "NetProps", "Entities", "EntityOutputs", "NavMesh", "Convars" ] )
{
	foreach( k, v in ROOT[_class].getclass() )
	{
		if ( !( k in ROOT ) && k != "IsValid" )
		{
			ROOT[k] <- ROOT[_class][k].bindenv( ROOT[_class] )
		}
	}
}

// Constants Folding
if (!("ConstantNamingConvention" in ROOT)) // make sure folding is only done once
{
	foreach (enum_table in Constants)
	{
		foreach (name, value in enum_table)
		{
			if (value == null)
				value = 0

			CONST[name] <- value
			ROOT[name] <- value
		}
	}
}

//// ROOT VARIABLES ////

::MaxPlayers <- MaxClients().tointeger()
::MaxWeapons = 8

::PlayerModels <-
[
    "models/player/scout.mdl",
    "models/player/scout.mdl",
    "models/player/sniper.mdl",
    "models/player/soldier.mdl",
    "models/player/demo.mdl",
    "models/player/medic.mdl",
    "models/player/heavy.mdl",
    "models/player/pyro.mdl",
    "models/player/spy.mdl",
    "models/player/engineer.mdl",
]

::RobotTransformer <-
{
	//// CLEANUP FUNCTION ////

	function CleanUp()
	{
		//Reset all variables
        for (local Index = 1; Index <= MaxPlayers ; Index++)
        {
			local Player = PlayerInstanceFromIndex(Index)

			if(Player && (Player.GetTeam()) == 2)
			{
				if (Player == null)
				{
					continue
				}

				local PlayerClass = Player.GetPlayerClass()
				Player.SetCustomModelWithClassAnimations(PlayerModels[PlayerClass])

				Player.ValidateScriptScope()
				local PlayerScope = Player.GetScriptScope()

				if( ("Wearables" in PlayerScope) )
				{
					foreach(Wearable in PlayerScope.Wearables)
					{
						Wearable.Kill()
					}
				}
				PlayerScope.Wearables = []
				if( ("TPWearables" in PlayerScope) )
				{
					foreach(TPWearable in PlayerScope.TPWearables)
					{
						TPWearable.Kill()
					}
				}
				PlayerScope.TPWearables = []
			}
        }

		printl("Robot Transformer Disabled")

		delete ::RobotTransformer
	}

	//// GAME EVENTS ////

	function OnGameEvent_recalculate_holidays(_)
	{ 
		if (GetRoundState() == 3)
		{
			CleanUp()
		}
	}

	//// HELPER FUNCTIONS ////

	function ClearPlayerModel(Player)
	{
		local PlayerClass = Player.GetPlayerClass()
		Player.SetCustomModelWithClassAnimations(PlayerModels[PlayerClass])
	}

	function GivePlayerWeapon(Player, ClassName, ItemID)
	{
		local Weapon = CreateByClassname(ClassName)
		SetPropInt(Weapon, "m_AttributeManager.m_Item.m_iItemDefinitionIndex", ItemID)
		SetPropBool(Weapon, "m_AttributeManager.m_Item.m_bInitialized", true)
		SetPropBool(Weapon, "m_bValidatedAttachedEntity", true)
		Weapon.SetTeam(Player.GetTeam())
		Weapon.DispatchSpawn()

		for (local Index = 0; Index < MaxWeapons; Index++)
		{
			local HeldWeapon = GetPropEntityArray(Player, "m_hMyWeapons", Index)
			if (HeldWeapon == null)
			{
				continue
			}
			if (HeldWeapon.GetSlot() != Weapon.GetSlot())
			{
				continue
			}
			HeldWeapon.Destroy()
			SetPropEntityArray(Player, "m_hMyWeapons", null, Index)
			break
		}

		Player.Weapon_Equip(Weapon)
		Player.Weapon_Switch(Weapon)

		return Weapon
	}
	function SetWeaponModel(Player, Args)
	{
		local Weapon = "Slot" in Args ? GetItemInSlot( Player, Args.Slot ) : Player.GetActiveWeapon()

		local PlayerScope = Player.GetScriptScope()
		local ModelIndex = PrecacheModel( "Model" in Args ? Args.Model : Args.Type )
		local TPWearable = CreateByClassname( "tf_wearable" )

		SetPropInt( Weapon, "m_nRenderMode", kRenderTransColor )
		SetPropInt( Weapon, "m_clrRender", 0 )

		SetPropInt( TPWearable, "m_nModelIndex", ModelIndex )
		SetPropBool( TPWearable, "m_AttributeManager.m_Item.m_bInitialized", true )
		SetPropBool( TPWearable, "m_bValidatedAttachedEntity", true )
		TPWearable.SetOwner(Player)
		SetPropEntity( TPWearable, "m_hOwner", Player)
		TPWearable.DispatchSpawn()
		SetPropBool( TPWearable, "m_bForcePurgeFixedupStrings", true )
		TPWearable.AcceptInput( "SetParent", "!activator", Player, Player )
		SetPropInt( TPWearable, "m_fEffects", 1|128 )

		if (!("TPWearables" in PlayerScope))
		{
			PlayerScope.TPWearables <- []
		}
		PlayerScope.TPWearables.append(TPWearable)

		return TPWearable
	}
	function GetItemInSlot(Player, Slot)
	{
		for ( local Child = Player.FirstMoveChild(); Child; Child = Child.NextMovePeer() )
		{
			if ( Child instanceof CBaseCombatWeapon && Child.GetSlot() == Slot )
			{
				return Child
			}
		}
	}

	function GivePlayerCosmetic(Player, ItemID, ModelPath = null)
	{
		local Weapon = CreateByClassname("tf_weapon_parachute")
		SetPropInt(Weapon, "m_AttributeManager.m_Item.m_iItemDefinitionIndex", 1101)
		SetPropBool(Weapon, "m_AttributeManager.m_Item.m_bInitialized", true)
		Weapon.SetTeam(Player.GetTeam())
		Weapon.DispatchSpawn()
		Player.Weapon_Equip(Weapon)
		local Wearable = GetPropEntity(Weapon, "m_hExtraWearable")
		Weapon.Kill()

		SetPropInt(Wearable, "m_AttributeManager.m_Item.m_iItemDefinitionIndex", ItemID)
		SetPropBool(Wearable, "m_AttributeManager.m_Item.m_bInitialized", true)
		SetPropBool(Wearable, "m_bValidatedAttachedEntity", true)
		Wearable.DispatchSpawn()

		// (optional) Set the model to something new. (Obeys econ's ragdoll physics when ragdolling as well)
		if (ModelPath)
		{
			Wearable.SetModelSimple(ModelPath)
		}

		// (optional) if one wants to delete the item entity, collect them within the player's scope, then send Kill() to the entities within the scope.
		Player.ValidateScriptScope()
		local PlayerScope = Player.GetScriptScope()

		if (!("Wearables" in PlayerScope))
		{
			PlayerScope.Wearables <- []
		}

		PlayerScope.Wearables.append(Wearable)

		return Wearable
	}
	function ClearPlayerCosmetics(Player)
	{
		for (local Next, Current = Player.FirstMoveChild(); Current != null; Current = Next)
		{
			SetPropBool(Current, "m_bForcePurgeFixedupStrings", true)

			Next = Current.NextMovePeer()
			
			if (Current instanceof CEconEntity)
			{
				Current.Destroy()
			}
		}
	}

	//// TRANSFORMER MAIN FUNCTIONS ////

	// SOLDIER TEMPLATES //
	function BigrockBurst(Player)
	{
		Player.SetPlayerClass(TF_CLASS_SOLDIER)
		SetPropInt(Player, "m_Shared.m_iDesiredPlayerClass", TF_CLASS_SOLDIER)
		Player.SetCustomModelWithClassAnimations("models/bots/soldier_boss/bot_soldier_boss.mdl")
		SetPropString(TransformerTarget, "m_PlayerClass.m_iszClassIcon", "soldier_burstfire")

		Player.AddCondEx(4, 0.75, null)
		Player.AddCondEx(51, 1, null)

		Player.SetUseBossHealthBar(true)
		Player.SetIsMiniBoss(true)
		Player.SetModelScale(1.75, 0)
		Player.AddCondEx(56, -1, null)

		ClearPlayerCosmetics(Player)
		GivePlayerWeapon(Player, "tf_weapon_rocketlauncher", 205)
		GivePlayerCosmetic(Player, 99, "models/player/items/soldier/soldier_viking.mdl")

		// Setting Character Attributes
		Player.AddCustomAttribute("max health additive bonus", 4000, 0)
		Player.SetHealth(4200)

		Player.AddCustomAttribute("move speed penalty", 0.5, 0)
		Player.AddCustomAttribute("damage force reduction", 0.4, 0)
		Player.AddCustomAttribute("airblast vulnerability multiplier", 0.4, 0)
		Player.AddCustomAttribute("override footstep sound set", 4, 0)

		Player.AddCustomAttribute("ammo regen", 100.0, 0)
		Player.AddCustomAttribute("voice pitch scale", 0, 0)

		// Setting Item Attributes
		local Primary = GetItemInSlot(Player, 0 )

		Primary.SetTeam(4)
		Primary.AddAttribute("damage bonus", 2, 0)
		Primary.AddAttribute("fire rate bonus", 0.2, 0)
		Primary.AddAttribute("faster reload rate", 0.4, 0)
		Primary.AddAttribute("clip size upgrade atomic", 5.0, 0)
	}

	// HEAVY TEMPLATES //
	function DeflectorHeavy(Player)
	{
		Player.SetPlayerClass(TF_CLASS_HEAVYWEAPONS)
		SetPropInt(Player, "m_Shared.m_iDesiredPlayerClass", TF_CLASS_HEAVYWEAPONS)
		Player.SetCustomModelWithClassAnimations("models/bots/heavy_boss/bot_heavy_boss.mdl")
		SetPropString(Player, "m_PlayerClass.m_iszClassIcon", "heavy_deflector")

		Player.AddCondEx(4, 0.75, null)
		Player.AddCondEx(51, 1, null)

		Player.SetUseBossHealthBar(true)
		Player.SetIsMiniBoss(true)
		Player.SetModelScale(1.75, 0)

		ClearPlayerCosmetics(Player)
		GivePlayerWeapon(Player, "tf_weapon_minigun", 850)
		GivePlayerCosmetic(Player, 840, "models/player/items/mvm_loot/heavy/robo_ushanka.mdl")

		// Setting Character Attributes
		Player.AddCustomAttribute("max health additive bonus", 4700, 0)
		Player.SetHealth(5000)

		Player.AddCustomAttribute("move speed penalty", 0.5, 0)
		Player.AddCustomAttribute("damage force reduction", 0.3, 0)
		Player.AddCustomAttribute("airblast vulnerability multiplier", 0.3, 0)
		Player.AddCustomAttribute("override footstep sound set", 2, 0)

		Player.AddCustomAttribute("ammo regen", 100.0, 0)
		Player.AddCustomAttribute("voice pitch scale", 0, 0)

		local Primary = GetItemInSlot(Player, 0 )

		Primary.SetTeam(4)
		Primary.AddAttribute("damage bonus", 1.5, 0)
		Primary.AddAttribute("attack projectiles", 1, 0)
	}
}

__CollectGameEventCallbacks(RobotTransformer)