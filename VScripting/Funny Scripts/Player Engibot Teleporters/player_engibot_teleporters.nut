printl("Player Engibot Teleporters Enabled")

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
::MaxWeapons <- 8

::TeleporterEntranceOrigin <- Vector(0,0,10000) //Must be somewhere out of bounds. Used to spawn an indestructible tele entrance

::ActivePlayerEngibot <- null
::TeleporterExitOrigin <- null
::TeleporterExitAngle <- null
::TeleporterExitParticle <- null
::LastTeleIn <- Time()

::PlayerEngibotTeleporterScript <-
{
	//// SCRIPT CLEANUP ////

	function CleanUp()
	{
		//Reset all variables
        for (local Index = 1; Index <= MaxPlayers ; Index++)
        {
            local Player = PlayerInstanceFromIndex(Index)
            if (Player == null) continue
            Player.TerminateScriptScope()
        }

		printl("Player Engibot Teleporters Disabled")

		delete ::PlayerEngibotTeleporterScript
	}

	//// GAME EVENTS ////

	function OnGameEvent_recalculate_holidays(_)
	{ 
		if (GetRoundState() == 3)
		{
			CleanUp()
		}
	}

	function OnGameEvent_player_spawn(params)
	{
		local Player = GetPlayerFromUserID(params.userid)

        if(TeleporterExitOrigin != null && params.team == TF_TEAM_BLUE)
        {
            local PlayerTeleportOrigin = TeleporterExitOrigin

            Player.Teleport(true, PlayerTeleportOrigin + Vector(0,0,18), true, TeleporterExitAngle, false, Vector())

            Player.AddCondEx(TF_COND_INVULNERABLE_CARD_EFFECT, 1, ActivePlayerEngibot)

			if(Time() - LastTeleIn < 1)
			{
				return
			}

            EmitSoundEx
			({
                sound_name = "mvm/mvm_tele_deliver.wav",
                origin = PlayerTeleportOrigin
            })

			LastTeleIn = Time()
        }
	}

	function OnGameEvent_object_destroyed(params)
	{
        if(ActivePlayerEngibot == null)
		{
			return
		}
        if(ActivePlayerEngibot.GetPlayerClass() != TF_CLASS_ENGINEER)
		{
			return
		}

        local BuildingOwner = GetPlayerFromUserID(params.userid)

        //Only execute for giant engis
        if(BuildingOwner != ActivePlayerEngibot)
		{
			return
		}

        //Check if destroyed object was a teleporter entrance
        if(params.objecttype != 1)
		{
			return
		}

        local Teleporter = EntIndexToHScript(params.index)

        //Check if entrance or exit was destroyed
        if(Teleporter.GetName() == "TeleporterEntrance")
		{
			return
		}
            
        PlayerEngibotTeleporterScript.RemoveTeleporterExit()
    }

	function OnGameEvent_object_detonated(params)
	{
        if(ActivePlayerEngibot != null && ActivePlayerEngibot.GetPlayerClass() != TF_CLASS_ENGINEER)
		{
			return
		}

        local BuildingDetonator = GetPlayerFromUserID(params.userid)

        //Only execute for giant engis
        if(BuildingDetonator != ActivePlayerEngibot)
		{
			return
		}

        //Check if destroyed object was a teleporter entrance
        if(params.objecttype != 1)
		{
			return
		}

        local Teleporter = EntIndexToHScript(params.index)

        //Check if entrance or exit was destroyed
        if(Teleporter.GetName() != "TeleporterEntrance")
        {
            PlayerEngibotTeleporterScript.RemoveTeleporterExit()
        }
        else
        {
            //UNDO YOU MAY NOT BUILD TELE ENTRANCES
            PlayerEngibotTeleporterScript.BlockEntranceBuilding(BuildingDetonator)
            ClientPrint(BuildingDetonator, 4, "NO ENTRANCES ALLOWED.")
        }
        
    }

	//// ENGINEER SETUP FUNCTIONS ////

	// Ban the construction of a tele entrance by spawning one out of bounds
	function BlockEntranceBuilding(Player)
	{
		if(Player == null)
		{
			return //Safeguard
		}

		local TeleporterEntrance = SpawnEntityFromTable
		("obj_teleporter", 
			{
			targetname = "TeleporterEntrance",
			TeamNum = TF_TEAM_BLUE,
			defaultupgrade = 2,
			teleporterType = 1,
			spawnflags = 2,
			origin = TeleporterEntranceOrigin
			}
		)
		EntFireByHandle(TeleporterEntrance, "SetBuilder", null, -1, Player, Player)
	}

	function SetTeleporterExitOrigin(Origin, Angles)
	{
		//Think is executed every tick but we dont want to do this if it didnt change

		if(TeleporterExitOrigin != null && TeleporterExitOrigin.ToKVString() == Origin.ToKVString())
		{
			return
		}

		EmitSoundEx({sound_name = "mvm/mvm_tele_activate.wav", channel = 6})

		TeleporterExitOrigin = Origin
		TeleporterExitOrigin.z = TeleporterExitOrigin.z

		TeleporterExitAngle = Angles

		//Ensures particle doesnt stack
		if(TeleporterExitParticle != null)
		{
			return
		}

		TeleporterExitParticle = SpawnEntityFromTable
		("info_particle_system",
		 {
			targetname = "EngineerTeleporterParticle",
			origin = TeleporterExitOrigin,
			effect_name = "teleporter_mvm_bot_persist",
			start_active = 1
			}
		)
	}

	function RemoveTeleporterExit()
	{
		if(TeleporterExitParticle != null)
		{
			TeleporterExitParticle.Kill()
			TeleporterExitParticle = null
		} 
		TeleporterExitOrigin = null
		TeleporterExitAngle = null
	}

	function MakePlayerEngibot(Player)
	{

		function EngibotThink()
		{
			if (self.GetPlayerClass() != 9)
			{
				delete PlayerThink.EngibotThink
			}

			local Building = null
			while (Building = FindByClassname(Building, "obj_*"))
			{
				if(GetPropEntity(Building, "m_hBuilder") != self) continue

				//Check if teleporter and is exit
				if(Building.GetClassname() == "obj_teleporter" && Building.GetName() != "TeleporterEntrance")
				{
					//If teleporter state is ready, set the origin of tele exit
					//This will cause player_spawn callback to teleport all blu players here and give temp uber
					local TeleporterState = GetPropInt(Building, "m_iState")

					if(TeleporterState == 2)
					{
						PlayerEngibotTeleporterScript.SetTeleporterExitOrigin(Building.GetOrigin(), Building.GetAbsAngles())

						//Teleporters should be instantly set to level 3 if not already
						local TeleporterLevel = GetPropInt(Building, "m_iHighestUpgradeLevel")
						if(TeleporterLevel != 3)
						{
							SetPropInt(Building, "m_iHighestUpgradeLevel", 3)
						}
					}
					else
					{
						PlayerEngibotTeleporterScript.RemoveTeleporterExit()
					}
				}
			}
		}

		ActivePlayerEngibot = Player

		Player.ValidateScriptScope()
		local PlayerScope = Player.GetScriptScope()

		PlayerScope.PlayerThink <- EngibotThink

		AddThinkToEnt(Player, "PlayerThink")

		PlayerEngibotTeleporterScript.BlockEntranceBuilding(Player)
	}
}

__CollectGameEventCallbacks(PlayerEngibotTeleporterScript)