QBCore = exports['qb-core']:GetCoreObject()

-- ======================
-- Utilidades / Compat
-- ======================
-- Devuelve la estadística 'stealth' o 'stamina' desde metadata del jugador (servidor guarda)
function GetPlayerStat(stat)
    local playerData = QBCore.Functions.GetPlayerData()
    if playerData and playerData.metadata and playerData.metadata.skills then
        return playerData.metadata.skills[stat] or 0
    end
    return 0
end


local zombies = {}
local zombieHealth = {}
local zombieData = {}
local currentZombieCount = 0
local zombieBlips = {}
local ZombieCorpses = {}
local lastNoisePos = nil
local lastNoiseTime = 0
local lastNoiseRadius = Config.HearingRadius
local playerInfected = false
local infectionEndTime = 0
local allyConfig = Config.Allies
local activeAllies = {}
local lastSupportCall = 0
local zombieGroup = Config.ZombieRelationshipGroup
local CurrentReviver = nil
local lastPropLoot = {}

local soundManager = exports['xsound']

local attackAnimations = {
    {dict = "anim@ingame@melee@unarmed@streamed_core_zombie", anim = "short_90_punch"},
    {dict = "anim@ingame@melee@unarmed@streamed_variations_zombie", anim = "heavy_punch_b_var_2"}
}

local VehicleAttackDistance = Config.VehicleAttackDistance
local VehicleEnterDistance = Config.VehiclePullOutDistance
local PushForce = Config.PushForce
local DistanceTarget = Config.DistanceTarget

Citizen.CreateThread(function()
    for _, zone in ipairs(Config.RedZones) do
        if zone.type == "poly" then
            zone.polyzone = PolyZone:Create(zone.points, {
                name   = zone.id,
                minZ   = zone.minZ,
                maxZ   = zone.maxZ,
                useZ = true,
                debugPoly = zone.debug or false
            })
        end
    end
  
    for _, zone in ipairs(Config.SafeZones) do
        if zone.type == "poly" then
            zone.polyzone = PolyZone:Create(zone.points, {
                name   = zone.id,
                minZ   = zone.minZ,
                maxZ   = zone.maxZ,
                useZ = true,
                debugPoly = zone.debug or false
            })
        end
    end
end)

Citizen.CreateThread(function()
    local allyHash = GetHashKey(allyConfig.relationshipGroup)
    local zombieHash = GetHashKey(zombieGroup)

    -- Crea los grupos de relación si no existen
    if not DoesRelationshipGroupExist(allyHash) then
        AddRelationshipGroup(allyConfig.relationshipGroup)
    end

    if not DoesRelationshipGroupExist(zombieHash) then
        AddRelationshipGroup(zombieGroup)
    end

    -- Odio mutuo (5)
    SetRelationshipBetweenGroups(5, allyHash, zombieHash)
    SetRelationshipBetweenGroups(5, zombieHash, allyHash)

    -- Aliados y jugadores = neutral (0)
    SetRelationshipBetweenGroups(0, allyHash, GetHashKey("PLAYER"))
    SetRelationshipBetweenGroups(0, GetHashKey("PLAYER"), allyHash)
    Wait(500)
end)

function spawnAlliesInVehicle(numAllies)
    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)

    -- Spawn coords aleatorios
    local spawnX = playerCoords.x + math.random(-allyConfig.spawnRadius, allyConfig.spawnRadius)
    local spawnY = playerCoords.y + math.random(-allyConfig.spawnRadius, allyConfig.spawnRadius)
    local spawnZ = playerCoords.z

    -- Crear el vehículo (opcional)
    local vehicleHash = GetHashKey(allyConfig.vehicleModel)
    RequestModel(vehicleHash)
    while not HasModelLoaded(vehicleHash) do
        Citizen.Wait(0)
    end

    local allyVehicle = CreateVehicle(vehicleHash, spawnX, spawnY, spawnZ, 0.0, true, true)
    SetVehicleOnGroundProperly(allyVehicle)
    SetEntityAsMissionEntity(allyVehicle, true, false)
    SetVehicleDoorsLocked(allyVehicle, 2)

    for seat = -1, math.min(numAllies - 1, allyConfig.maxAlliesInVehicle - 1) do
        -- 1) Elegimos modelo aleatorio:
        local randomModelName = allyConfig.pedModels[math.random(#allyConfig.pedModels)]
        local pedHash = GetHashKey(randomModelName)

        RequestModel(pedHash)
        while not HasModelLoaded(pedHash) do
            Citizen.Wait(0)
        end

        -- 2) Creamos el ally con ese modelo
        local allyPed = CreatePedInsideVehicle(allyVehicle, 4, pedHash, seat, true, true)
        local playerGroup = GetPlayerGroup(PlayerId())
        SetPedAsGroupMember(allyPed, playerGroup)
        SetPedNeverLeavesGroup(allyPed, true)

        table.insert(activeAllies, allyPed)

        -- 3) Ajustes de combate (igual que antes)
        SetPedCombatAttributes(allyPed, 46, true)
        SetPedCombatAbility(allyPed, 2)
        SetPedCombatMovement(allyPed, 2)
        SetPedCombatRange(allyPed, 2)
        SetPedCanSwitchWeapon(allyPed, true)
        SetPedAccuracy(allyPed, 75)
        local randomWeaponName = allyConfig.weapons[math.random(#allyConfig.weapons)]
        local weaponHash = GetHashKey(randomWeaponName)   
        GiveWeaponToPed(allyPed, weaponHash, 9999, false, true)
        SetCurrentPedWeapon(allyPed, weaponHash, true)
        SetPedRelationshipGroupHash(allyPed, GetHashKey(allyConfig.relationshipGroup))
        SetCanAttackFriendly(allyPed, false, false)

        local blip = AddBlipForEntity(allyPed)
        SetBlipSprite(blip, 487)
        SetBlipColour(blip, 3)
        SetBlipScale(blip, 0.9)
        BeginTextCommandSetBlipName("STRING")
        AddTextComponentString("MERC")
        EndTextCommandSetBlipName(blip)

        -- Marca al ally como "Misión"
        SetEntityAsMissionEntity(allyPed, true, false)

        -- Salir del vehículo y comportamiento
        Citizen.CreateThread(function()
            Citizen.Wait(1000)
            TaskLeaveVehicle(allyPed, allyVehicle, 0)
            while IsPedInAnyVehicle(allyPed, false) do
                Citizen.Wait(500)
            end

            -- IA: seguir al jugador y atacar zombis
            while DoesEntityExist(allyPed) do
                Citizen.Wait(1500)
                if IsPedDeadOrDying(allyPed, true) then break end

                local playerPed = PlayerPedId()
                local pCoords = GetEntityCoords(PlayerPedId())
                local allyCoords = GetEntityCoords(allyPed)
                local distPlayer = #(pCoords - allyCoords)
                local followDist = allyConfig.followDistance

                -- Detectamos “muerte real” del jugador
                local playerDead = IsEntityDead(playerPed)

                if playerDead then
                    -- Si permitimos reanimar y nadie está haciéndolo, iniciamos CPR
                    if allyConfig.AllowAlliesRevive and CurrentReviver == nil then
                        CurrentReviver = allyPed
                        ClearPedTasks(allyPed)
                        SetBlockingOfNonTemporaryEvents(allyPed, true)
                        Citizen.CreateThread(function()
                            -- 1) Moverse al jugador
                            TaskGoToEntity(allyPed, playerPed, 60000, 2.0, 2.0, 1073741824, 0)
                            while #(GetEntityCoords(allyPed) - GetEntityCoords(playerPed)) > 2.0 do
                                Citizen.Wait(200)
                                if not DoesEntityExist(allyPed) or IsEntityDead(allyPed) then
                                    CurrentReviver = nil
                                    return
                                end
                            end
                            -- 2) Animación de CPR
                            local dict, anim = "mini@cpr@char_a@cpr_str", "cpr_pumpchest"
                            RequestAnimDict(dict); while not HasAnimDictLoaded(dict) do Citizen.Wait(0) end
                            TaskPlayAnim(allyPed, dict, anim, 8.0, -8.0, 12000, 1, 0, false, false, false)
                            Citizen.Wait(12000)
                            -- 3) Revive completo con ESX AmbulanceJob
                            TriggerServerEvent('zombies:allyRevivePlayer', GetPlayerServerId(PlayerId()))

                            -- Limpiar tareas y desbloquear
                            ClearPedTasksImmediately(allyPed)
                            SetBlockingOfNonTemporaryEvents(allyPed, false)
                            QBCore.Functions.Notify("You been healed")
                            CurrentReviver = nil
                        end)
                    else
                        -- Si no reaniman, al menos acércate al cuerpo
                        local dist = #(GetEntityCoords(allyPed) - GetEntityCoords(playerPed))
                        if dist > 2.0 then
                            TaskGoToEntity(allyPed, playerPed, -1, 2.0, 2.0, 1073741824, 0)
                        else
                            TaskStandStill(allyPed, 1500)
                        end
                    end

                else
                    -- IA normal: buscar y atacar zombies o seguir al jugador
                    local foundZombie = findNearestZombie(allyPed, allyConfig.attackRange)
                    if foundZombie then
                        TaskCombatPed(allyPed, foundZombie, 0, 16)
                    else
                        local distPlayer = #(GetEntityCoords(playerPed) - GetEntityCoords(allyPed))
                        if distPlayer > allyConfig.followDistance then
                            TaskGoToEntity(allyPed, playerPed, -1, 2.0, 2.0, 1073741824, 0)
                        else
                            TaskStandStill(allyPed, 1500)
                        end
                    end
                end

            end

            if DoesBlipExist(blip) then
                RemoveBlip(blip)
            end
        end)
    end
end

function findNearestZombie(allyPed, range)
    local allyCoords = GetEntityCoords(allyPed)
    local nearest = nil
    local nearestDist = range or 50.0

    for _, zombie in ipairs(zombies) do
        if DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) then
            local zCoords = GetEntityCoords(zombie)
            local dist = #(allyCoords - zCoords)
            if dist < nearestDist then
                nearestDist = dist
                nearest = zombie
            end
        end
    end

    return nearest
end

RegisterCommand("zup", function(source, args, raw)
    local currentTime = GetGameTimer() -- Devuelve el tiempo en ms desde que empezó la sesión
    -- Comprobar si ha pasado el cooldown
    if currentTime - lastSupportCall < allyConfig.SupportCooldown then
        local remaining = (allyConfig.SupportCooldown - (currentTime - lastSupportCall)) / 1000
        QBCore.Functions.Notify(("Need to wait %d seconds before call for support"):format(math.ceil(remaining)))
        return
    end

    -- Si pasó el cooldown, actualizamos el lastSupportCall y ejecutamos la función
    lastSupportCall = currentTime

    local num = tonumber(args[1]) or 2
    spawnAlliesInVehicle(num)
    QBCore.Functions.Notify("Allies are here to help you")
end, false)

function playZombieAttack(zombie)
    local attack = attackAnimations[math.random(#attackAnimations)]
    RequestAnimDict(attack.dict)
    while not HasAnimDictLoaded(attack.dict) do
        Wait(0)
    end
    TaskPlayAnim(zombie, attack.dict, attack.anim, 8.0, -8.0, -1, 1, 0, false, false, false)
end

function IsNight()
    local hour = GetClockHours()
    return (hour >= 20 or hour < 6)
end

function GetVisionDistance()
    if IsNight() then
        return Config.NightVisionDistance
    else
        return Config.DayVisionDistance
    end
end

function makeNoise(coords, radius)
    lastNoisePos = coords
    lastNoiseTime = GetGameTimer()
    lastNoiseRadius = radius
end

function GetNoisePositionIfRecent()
    if lastNoisePos and (GetGameTimer() - lastNoiseTime) < Config.NoiseMemoryTime then
        return lastNoisePos, lastNoiseRadius
    end
    return nil, 0
end






-- 🔹 Detección visual más realista (reemplazar función anterior)
function canZombieSeePlayer(zombie, playerPed, distance)
    -- No pueden ver demasiado lejos
    if distance > GetVisionDistance() then
        return false
    end

    -- Si zombie está aturdido o sin IA, no ve
    if IsPedRagdoll(zombie) or IsPedDeadOrDying(zombie, true) then
        return false
    end

    -- Ángulo de visión limitado (unos 120 grados frontales)
    local zForward = GetEntityForwardVector(zombie)
    local toPlayer = GetEntityCoords(playerPed) - GetEntityCoords(zombie)
    local zForward2D = vector3(zForward.x, zForward.y, 0.0)
    local toPlayer2D = vector3(toPlayer.x, toPlayer.y, 0.0)

    local mag1 = #(zForward2D)
    local mag2 = #(toPlayer2D)
    if mag1 == 0 or mag2 == 0 then return false end

    local dot = (zForward2D.x * toPlayer2D.x + zForward2D.y * toPlayer2D.y) / (mag1 * mag2)
    dot = math.max(-1, math.min(1, dot)) -- clamp
    local angle = math.deg(math.acos(dot))

    -- Cono de visión configurable (120 por defecto)
    local visionAngle = Config.ZombieVisionAngle or 120.0
    if angle > visionAngle then
        return false
    end

    -- Línea de visión (raycast)
    if not HasEntityClearLosToEntity(zombie, playerPed, 17) then
        return false
    end

    -- Probabilidad basada en iluminación y movimiento y skill
    local chance = 100

    if IsNight() then
        chance = chance - (Config.NightDetectionPenalty or 40)
    end
    if IsPedCrouching(playerPed) then
        chance = chance - (Config.CrouchDetectionPenalty or 30)
    end
    if IsPedWalking(playerPed) then
        chance = chance + (Config.WalkDetectionBonus or 0)
    end
    if IsPedSprinting(playerPed) then
        chance = chance + (Config.RunDetectionBonus or 20)
    end

    -- Aplica skill de sigilo (si existe)
    local stealthSkill = 0
    if GetPlayerStat then
        stealthSkill = tonumber(GetPlayerStat("stealth")) or 0
    end
    chance = chance - math.floor(stealthSkill / 2) -- cada 2 puntos de stealth reduce 1% detection

    -- Asegúrate de que chance esté en rango [1, 100]
    chance = math.max(1, math.min(100, chance))

    return math.random(100) <= chance
end







function damageVehicle(vehicle)
    local currentEngineHealth = GetVehicleEngineHealth(vehicle)
    local newHealth = currentEngineHealth - Config.VehicleDamageOnAttack
    if newHealth < 0 then newHealth = 0 end
    SetVehicleEngineHealth(vehicle, newHealth)

    ApplyForceToEntity(vehicle, 1, 0.0, -PushForce, 0.2, 0.0, 0.0, 0.0, false, true, true, false, true, true)

    local xOffset = (math.random() - 0.5) * 0.5
    local yOffset = (math.random() - 0.5) * 0.5
    local zOffset = 0.0
    SetVehicleDamage(vehicle, xOffset, yOffset, zOffset, 50.0, 0.1, true)
end

function pullPlayerOutOfVehicle(zombie, playerPed, vehicle, zombieType)
    -- Reproducir una animación de "tirón" en el zombie para simular que está sacando al jugador
    local pullAnim = { dict = "anim@heists@prison_heistig1_p1_guard_checks_bus", anim = "loop", flag = 49 }
    RequestAnimDict(pullAnim.dict)
    while not HasAnimDictLoaded(pullAnim.dict) do
        Citizen.Wait(0)
    end
    TaskPlayAnim(zombie, pullAnim.dict, pullAnim.anim, 8.0, -8.0, 2000, pullAnim.flag, 0, false, false, false)
    
    -- Espera breve para dar tiempo a que se vea el efecto del zombie tirando al jugador
    Citizen.Wait(500)
    
    -- Forzar la salida del vehículo del jugador
    if vehicle and vehicle ~= 0 then
        SetEntityAsMissionEntity(vehicle, true, true)
        TaskLeaveVehicle(playerPed, vehicle, 4160)
    end
    
    Citizen.Wait(100)
    
    -- Activar el ragdoll en el jugador durante 1000ms para simular su caída natural
    SetPedToRagdoll(playerPed, 1000, 1000, 0, true, true, false)
    
    -- Opcional: reproducir la animación de ataque del zombie y aplicar daño al jugador
    playZombieAttack(zombie)
    local health = GetEntityHealth(playerPed)
    SetEntityHealth(playerPed, health - zombieType.damage)
end

function searchArea(zombie, coords, duration)
    TaskGoToCoordAnyMeans(zombie, coords.x, coords.y, coords.z, 1.0, 0, 0, 786603, 0)
    local endTime = GetGameTimer() + duration
    while GetGameTimer() < endTime and DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) do
        Wait(500)
    end

    if DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) then
        local animDict = "anim@ingame@move_m@zombie@strafe"
        local animName = "idle"

        RequestAnimDict(animDict)
        while not HasAnimDictLoaded(animDict) do
            Wait(0)
        end
        TaskPlayAnim(zombie, animDict, animName, 8.0, -8.0, -1, 1, 0, false, false, false)

        Wait(5000)
        ClearPedTasks(zombie)
        TaskWanderStandard(zombie, 10.0, 10)
    end
end

function isInZone(coords, zoneCoords, radius)
    return #(coords - zoneCoords) <= radius
end

function playerInRedZone()
    local coords = GetEntityCoords(PlayerPedId())
    for _, zone in ipairs(Config.RedZones) do
        if zone.type == "circle" and #(coords - zone.coords) <= zone.radius then
            return true
        elseif zone.type == "poly" and zone.polyzone and zone.polyzone:isPointInside(coords) then
            return true
        end
    end

    return false
end


function getCurrentRedZone()
    local coords = GetEntityCoords(PlayerPedId())
    for _, zone in ipairs(Config.RedZones) do
        if zone.type == "circle" then
            if #(coords - zone.coords) <= zone.radius then
                return zone
            end
        elseif zone.type == "poly" and zone.polyzone then
            if zone.polyzone:isPointInside(coords) then
                return zone
            end
        end
    end

    return nil
end

function zombieInSafeZone(zombieCoords)
    for _, zone in ipairs(Config.SafeZones) do
        if zone.type == "circle" then
            if #(zombieCoords - zone.coords) <= zone.radius then
                return true
            end
        elseif zone.type == "poly" and zone.polyzone then
            if zone.polyzone:isPointInside(zombieCoords) then
                return true
            end
        end
    end

    return false
end

local zombieStates = {}

function updateZombieMovementStyle(zombie, zombieType, playerPed, distanceToPlayer)
    local playerSpeed = GetEntitySpeed(playerPed)
    local isPlayerSprinting = playerSpeed > 2.0 -- umbral para "sprint"

    if not zombieStates[zombie] then
        -- Guardar estado inicial
        zombieStates[zombie] = {isRunning = false, originalClipset = nil}
    end

    if zombieStates[zombie].originalClipset == nil then
        -- Guardar un clipset original (el que ya tiene puesto)
        zombieStates[zombie].originalClipset = zombieType.clipsets[1] 
    end

    if isPlayerSprinting and distanceToPlayer > 2.0 then
        -- Quitar clipset y correr
        if not zombieStates[zombie].isRunning then
            -- Cambiar a modo correr
            ResetPedMovementClipset(zombie, 1.0)
            Wait(500)
            -- Asignar tarea con TaskGoToEntity con mayor velocidad
            TaskGoToEntity(zombie, playerPed, -1, 0.0, zombieType.speed, 1073741824, 0)
            zombieStates[zombie].isRunning = true
        else
            -- Ya está corriendo, asegurarse de que sigue persiguiendo
            TaskGoToEntity(zombie, playerPed, -1, 0.0, zombieType.speed, 1073741824, 0)
        end
    else
        -- Volver a clipset normal
        if zombieStates[zombie].isRunning then
            local clipset = zombieStates[zombie].originalClipset
            RequestAnimSet(clipset)
            while not HasAnimSetLoaded(clipset) do
                Wait(0)
            end
            SetPedMovementClipset(zombie, clipset, 1.0)
            Wait(500)
            TaskGoToEntity(zombie, playerPed, -1, 0.0, 1.0, 1073741824, 0)
            zombieStates[zombie].isRunning = false
        else
            -- Ya está en modo normal, asegurar que persigue con velocidad normal
            TaskGoToEntity(zombie, playerPed, -1, 0.0, 1.0, 1073741824, 0)
        end
    end
end

function GetNearbyVehicles(coords, radius)
    local vehicles = {}
    local handle, veh = FindFirstVehicle()
    local success

    if veh and veh ~= 0 then
        repeat
            local vehCoords = GetEntityCoords(veh)
            local dist = #(vehCoords - coords)
            if dist <= radius then
                table.insert(vehicles, veh)
            end
            success, veh = FindNextVehicle(handle)
        until not success
        EndFindVehicle(handle)
    end

    return vehicles
end

function handleSpecialZombie(zombie, zombieType, playerPed, distance, zombieCoords, playerCoords, data)
    if zombieType.special == "super_jump" then
        if not data.nextJump or GetGameTimer() > data.nextJump then
            TaskJump(zombie, true)
            ApplyForceToEntity(zombie, 1, 0.0, 0.0, 10.0, 0.0, 0.0, 0.0, 0, true, true, true, false, true)
            data.nextJump = GetGameTimer() + (zombieType.jump_interval or 5000)
        end
    elseif zombieType.special == "electric" then
        if not data.nextElectric or GetGameTimer() > data.nextElectric then
            if not HasNamedPtfxAssetLoaded("core") then
                RequestNamedPtfxAsset("core")
                while not HasNamedPtfxAssetLoaded("core") do
                    Citizen.Wait(1)
                end
            end
            local positions = {
                {x = 0.0, y = 0.0, z = 0.0},
                {x = 0.5, y = 0.0, z = 0.5},
                {x = -0.5, y = 0.0, z = 0.5},
                {x = 0.0, y = 0.5, z = 0.5},
                {x = 0.0, y = -0.5, z = 0.5}
            }
            for _, pos in ipairs(positions) do
                UseParticleFxAssetNextCall("core")
                local particleFx = StartParticleFxLoopedOnEntity("ent_dst_elec_fire_sp", zombie, pos.x, pos.y, pos.z, 0.0, 0.0, 0.0, 1.0, false, false, false)
                Citizen.SetTimeout(zombieType.electric_duration or 1000, function()
                    StopParticleFxLooped(particleFx, false)
                end)
            end
            data.nextElectric = GetGameTimer() + (zombieType.electric_interval or 5000)
        end
    
        if distance < 2.0 and (not data.nextTaser or GetGameTimer() > data.nextTaser) then
            SetPedToRagdoll(playerPed, 1000, 1000, 0, true, true, false)
            -- Aplicar el daño eléctrico adicional
            local currentHealth = GetEntityHealth(playerPed)
            SetEntityHealth(playerPed, currentHealth - (zombieType.electricDamage or 0))
            data.nextTaser = GetGameTimer() + 5000
        end    
    elseif zombieType.special == "smoke" then
        if not data.nextSmoke or GetGameTimer() > data.nextSmoke then
            if not HasNamedPtfxAssetLoaded("core") then
                RequestNamedPtfxAsset("core")
                while not HasNamedPtfxAssetLoaded("core") do
                    Citizen.Wait(1)
                end
            end
            UseParticleFxAssetNextCall("core")
            local smokeFx = StartParticleFxLoopedOnEntity("exp_grd_grenade_smoke", zombie, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, false, false, false)
            Citizen.SetTimeout(zombieType.smoke_duration or 3000, function()
                StopParticleFxLooped(smokeFx, false)
            end)
            data.nextSmoke = GetGameTimer() + (zombieType.smoke_interval or 5000)
        end
    elseif zombieType.special == "explosive" then
        if distance < (zombieType.explosion_radius or 3.0) then
            AddExplosion(zombieCoords.x, zombieCoords.y, zombieCoords.z, 5, zombieType.explodeDamage or 2.0, true, false, 1.0)
            SetEntityHealth(zombie, 0)
        end
    elseif zombieType.special == "psycho" then
        if not data.nextTeleport or GetGameTimer() > data.nextTeleport then
            local offsetX = math.random(-10, 10)
            local offsetY = math.random(-10, 10)
            local targetCoords = vector3(playerCoords.x + offsetX, playerCoords.y + offsetY, playerCoords.z)
            SetEntityCoords(zombie, targetCoords.x, targetCoords.y, targetCoords.z)
            data.nextTeleport = GetGameTimer() + (zombieType.teleport_interval or 5000)
        end

        if not data.nextPush or GetGameTimer() > data.nextPush then
            SetPedToRagdoll(playerPed, 2000, 2000, 0, true, true, false)
            ApplyForceToEntity(playerPed, 1, 20.0, 0, 10.0, 0, 0, 0, 0, true, true, true, true, true)
            
            local vehicles = GetNearbyVehicles(zombieCoords, 10.0) -- Asegúrate de tener o definir esta función
            for _, veh in ipairs(vehicles) do
                if DoesEntityExist(veh) and not IsPedAPlayer(veh) then
                    ApplyForceToEntity(veh, 1, 40.0, 0, 20.0, 0, 0, 0, 0, true, true, true, true, true)
                end
            end
            data.nextPush = GetGameTimer() + (zombieType.force_application_interval or 5000)
        end
    end
end

RegisterCommand("cure", function(source, args, rawCommand)
    if not playerInfected then
        QBCore.Functions.Notify("Not infected")
        return
    end

    local playerPed = PlayerPedId()
    local cureItem = Config.Infection.cureItem
    QBCore.Functions.TriggerCallback('zombies:hasCureItem', function(hasItem)
        if hasItem then
            local dict = 'mp_suicide'
            local clip = 'pill'
            RequestAnimDict(dict)
            while not HasAnimDictLoaded(dict) do
                Citizen.Wait(0)
            end

            local propModel = GetHashKey("xm3_prop_xm3_pill_01a")
            RequestModel(propModel)
            while not HasModelLoaded(propModel) do
                Citizen.Wait(0)
            end
            local prop = CreateObject(propModel, 0.0, 0.0, 0.0, true, true, false)
            local boneIndex = GetPedBoneIndex(playerPed, 57005)
            AttachEntityToEntity(prop, playerPed, boneIndex, 0.05, -0.02, -0.03, 150.0, 340.0, 170.0, true, true, false, true, 1, true)
            
            TaskPlayAnim(playerPed, dict, clip, 8.0, -8.0, 2500, 49, 0, false, false, false)
            --print(">> Iniciando animación de cura...")
            Citizen.Wait(2500)
            
            ClearPedTasks(playerPed)
            DeleteObject(prop)
            
            -- Enviar el evento al servidor para que remueva el ítem y cure la infección
            TriggerServerEvent("zombies:cureInfection")
            --print(">> Cureitem consumido, se ha enviado el evento para curar la infección.")
        else
            QBCore.Functions.Notify("Need the cure item")
        end
    end, cureItem)
end, false)

RegisterNetEvent("zombies:playerInfected")
AddEventHandler("zombies:playerInfected", function()
    --print(">> Evento zombies:playerInfected recibido - playerInfected:", playerInfected)
    if not playerInfected then
        playerInfected = true
        --print(">> Player infectado, iniciando efecto y animación de tos. (Ahora playerInfected:", playerInfected, ")")
        infectionEndTime = GetGameTimer() + Config.Infection.duration

        -- Aplicar efecto visual con transición
        Citizen.CreateThread(function()
            SetTimecycleModifier(Config.Infection.visualEffect)
            local strength = 0.0
            while strength < 1.0 do
                strength = strength + Config.Infection.visualTransitionStep
                SetTimecycleModifierStrength(strength)
                Citizen.Wait(Config.Infection.visualTransitionDelay)
            end
        end)

        -- Iniciar animación de tos periódica mientras esté infectado
        Citizen.CreateThread(function()
            while playerInfected do
                local playerPed = PlayerPedId()
                RequestAnimDict(Config.Infection.coughAnimation.dict)
                while not HasAnimDictLoaded(Config.Infection.coughAnimation.dict) do
                    Citizen.Wait(0)
                end
                TaskPlayAnim(playerPed, Config.Infection.coughAnimation.dict, Config.Infection.coughAnimation.anim, 8.0, -8.0, Config.Infection.coughAnimation.duration, Config.Infection.coughAnimation.flag, 0, false, false, false)
                Citizen.Wait(Config.Infection.coughAnimation.interval)
                if GetGameTimer() > infectionEndTime then
                    playerInfected = false
                end
            end

            -- Remover efecto visual con transición al curarse
            Citizen.CreateThread(function()
                --print(">> Finalizando efecto visual de infección")
                local strength = 1.0
                while strength > 0.0 do
                    strength = strength - Config.Infection.visualTransitionStep
                    SetTimecycleModifierStrength(strength)
                    Citizen.Wait(Config.Infection.visualTransitionDelay)
                end
                ClearTimecycleModifier()
                --print(">> Efecto visual removido")
            end)
        end)

        -- (Nueva parte) Hilo para ejecutar ragdoll periódicamente
        Citizen.CreateThread(function()
            while playerInfected do
                local playerPed = PlayerPedId()
                -- Asegurarse de que el jugador no esté en vehículo u otra situación que impida el ragdoll
                if not IsPedInAnyVehicle(playerPed, false) then
                    SetPedToRagdoll(playerPed, 1000, 1000, 0, true, true, false)
                end
                -- Esperar el intervalo deseado (por ejemplo, 15 segundos)
                Citizen.Wait(15000)
            end
        end)

        Citizen.CreateThread(function()
            local playerPed = PlayerPedId()
            local targetClipset = "move_m@injured"  -- Clipset que simula un andar herido
            RequestAnimSet(targetClipset)
            while not HasAnimSetLoaded(targetClipset) do
                Citizen.Wait(0)
            end
            -- El tercer parámetro es la velocidad de mezcla; un valor menor hace que la transición sea más lenta
            local blendSpeed = 0.5  -- Ajusta este valor según la rapidez que desees en la transición
            SetPedMovementClipset(playerPed, targetClipset, blendSpeed)
        end)
        
        Citizen.CreateThread(function()
            while playerInfected do
                -- Deshabilitar controles de disparo y apuntado
                DisableControlAction(0, 24, true) -- Deshabilita disparar (generalmente el botón izquierdo del mouse)
                DisableControlAction(0, 25, true) -- Deshabilita apuntar (generalmente botón derecho del mouse)
                -- Si deseas deshabilitar otras acciones, puedes agregarlas aquí
                Citizen.Wait(1000)  -- Se ejecuta cada frame
            end
        end)

        Citizen.CreateThread(function()
            while playerInfected do
                local playerPed = PlayerPedId()
                local currentHealth = GetEntityHealth(playerPed)
                local newHealth = currentHealth - Config.Infection.DamagePerInterval
                -- Evita que la salud baje de 0
                if newHealth < 0 then newHealth = 0 end
                SetEntityHealth(playerPed, newHealth)
                -- Espera el intervalo definido en la configuración
                Citizen.Wait(Config.Infection.DamageInterval)
            end
        end)
    end
end)

RegisterNetEvent("zombies:infectionCured")
AddEventHandler("zombies:infectionCured", function()
    --print(">> Evento zombies:infectionCured recibido en el cliente: se debe detener la infección.")
    if playerInfected then
        playerInfected = false

        -- Remover el efecto visual con transición suave
        Citizen.CreateThread(function()
            local strength = 1.0
            while strength > 0.0 do
                strength = strength - Config.Infection.visualTransitionStep
                SetTimecycleModifierStrength(strength)
                Citizen.Wait(Config.Infection.visualTransitionDelay)
            end
            ClearTimecycleModifier()
            --print(">> Efecto visual removido, la infección se ha curado.")
        end)

        Citizen.CreateThread(function()
            local playerPed = PlayerPedId()
            local blendSpeed = 1.0  -- Puedes ajustar el blend para una transición suave de vuelta a la normalidad
            ResetPedMovementClipset(playerPed, blendSpeed)
        end)        
    end
end)

function zombieEatPlayer(zombie)
    local dict = "amb@world_human_gardener_plant@female@idle_a"
    local anim = "idle_c_female"

    RequestAnimDict(dict)
    while not HasAnimDictLoaded(dict) do
        Citizen.Wait(0)
    end

    -- Posición actual del zombie (para re-colocarlo en el suelo si hace falta).
    local coords = GetEntityCoords(zombie)
    local heading = GetEntityHeading(zombie)

    TaskPlayAnimAdvanced(
        zombie,
        dict,
        anim,
        coords.x, coords.y, coords.z,
        0.0, 0.0, heading,  -- Rotación en ejes X,Y + heading para el Z
        8.0, -8.0,
        -1,                 -- Duración (-1 = hasta que la cortes)
        1,                  -- Flag 1 = loop
        0.0,                -- PlaybackRate
        0, 0                -- lockX, lockY (si no quieres que se mueva)
    )
end

function playZombieSpawnAnim(zombie)
    local dict = "anim@scripted@surv@ig2_zombie_spawn@runner@"   -- Diccionario de animaciones de ejemplo
    local anim = "action_02"

    RequestAnimDict(dict)
    while not HasAnimDictLoaded(dict) do
        Wait(0)
    end

    -- Reproducimos la animación durante 3 segundos.
    TaskPlayAnim(zombie, dict, anim, 8.0, -8.0, 3000, 1, 0, false, false, false)
    Wait(3000)

    -- Liberamos al zombie para que continúe con lo demás
    ClearPedTasks(zombie)
end

function DrawZombieHealthBar(coords, healthRatio, level)
    local onScreen, _x, _y = World3dToScreen2d(coords.x, coords.y, coords.z)
    if not onScreen then
        return
    end

    -- Si la barra está activada, dibujamos la barra
    if Config.ShowZombieHealthBar then
        ------------------------------------------------
        -- Barra (fondo y parte roja)
        ------------------------------------------------
        local barWidth  = 0.04
        local barHeight = 0.008
        local backgroundAlpha = 150
        local barAlpha = 200

        DrawRect(_x, _y, barWidth, barHeight, 0, 0, 0, backgroundAlpha)

        local barCurrentWidth = barWidth * healthRatio
        local barOffsetX = (barWidth - barCurrentWidth) / 2
        DrawRect(_x - barOffsetX, _y, barCurrentWidth, barHeight, 200, 0, 0, barAlpha)

        ------------------------------------------------
        -- Nivel, si está activado
        ------------------------------------------------
        if Config.ShowZombieLevel then
            -- “Tag” rojo a la izquierda de la barra
            local tagWidth  = 0.015
            local tagHeight = 0.02
            local tagX = _x - (barWidth / 2) - (tagWidth / 2) - 0.003
            local tagY = _y

            DrawRect(tagX, tagY, tagWidth, tagHeight, 200, 0, 0, 0)

            -- Texto del nivel centrado en ese rect
            SetTextFont(4)
            SetTextScale(0.40, 0.40)
            SetTextProportional(1)
            SetTextCentre(true)
            SetTextEntry("STRING")
            AddTextComponentString("Lv: "..tostring(level))

            local textOffsetY = 0.017
            DrawText(tagX, tagY - textOffsetY)
        end

    else
        ------------------------------------------------
        -- Si la barra está DESACTIVADA, dibujamos SOLO el nivel en el centro
        ------------------------------------------------
        if Config.ShowZombieLevel then
            local tagWidth  = 0.03  -- Un poco más ancho si quieres
            local tagHeight = 0.03
            -- Simplemente centrado en _x,_y
            DrawRect(_x, _y, tagWidth, tagHeight, 200, 0, 0, 0)

            SetTextFont(4)
            SetTextScale(0.45, 0.45)
            SetTextProportional(1)
            SetTextCentre(true)
            SetTextEntry("STRING")
            AddTextComponentString("Lv: "..tostring(level))

            local textOffsetY = 0.01
            DrawText(_x, _y - textOffsetY)
        end
    end
end

Citizen.CreateThread(function()
    while true do
        Citizen.Wait(0) -- cada frame

        -- Recorremos zombies
        for _, zombie in ipairs(zombies) do
            if DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) then
                local playerPed = PlayerPedId()
                local zCoords = GetEntityCoords(zombie)
                local dist = #(GetEntityCoords(playerPed) - zCoords)
                
                if dist < 30.0 then
                    local currentHealth = GetEntityHealth(zombie)
                    local maxHealth = zombieData[zombie] and zombieData[zombie].maxHealth or 200
                    local level = zombieData[zombie] and zombieData[zombie].level or 1
                    local isBoss = zombieData[zombie] and zombieData[zombie].isBoss
                    
                    local healthRatio = 0
                    if maxHealth > 0 and currentHealth > 0 then
                        healthRatio = currentHealth / maxHealth
                    end

                    local barPos = vector3(zCoords.x, zCoords.y, zCoords.z + 1.0)
                    DrawZombieHealthBar(barPos, healthRatio, level)
                end
            end
        end
    end
end)

function spawnZombie()
    -- Primero comprobamos si el jugador está en una redzone
    local zone = getCurrentRedZone()
    if not zone then
        -- Si no está en ninguna redzone, no spawneamos
        return
    end

    -- Límite de zombies activos
    if currentZombieCount >= Config.MaxZombiesPerPlayer then
        return
    end

    local playerPed = PlayerPedId()
    local playerCoords = GetEntityCoords(playerPed)
    
    -- Elegimos coords aleatorias cerca del jugador
    local spawnX = playerCoords.x + math.random(-Config.SpawnRadius, Config.SpawnRadius)
    local spawnY = playerCoords.y + math.random(-Config.SpawnRadius, Config.SpawnRadius)
    local spawnZ = playerCoords.z + 50.0  -- Empezar arriba para encontrar suelo

    -- Buscar altura de suelo
    local foundGround, groundZ = GetGroundZFor_3dCoord(spawnX, spawnY, spawnZ, false)
    local tries = 0
    while (not foundGround) and (tries < 100) do
        spawnZ = spawnZ - 1.0
        foundGround, groundZ = GetGroundZFor_3dCoord(spawnX, spawnY, spawnZ, false)
        tries = tries + 1
        Wait(200)
    end
    
    if not foundGround then
        return
    end

    spawnZ = groundZ

    -- Ahora elegimos el tipo de zombi según Config.SpawnZoneMode
    local chosenTypeKey = nil

    if Config.SpawnZoneMode == "zombie" then
        -- MODO "zombie": usar la lista de tipos especificados en zone.zTypes
        if not zone.zTypes or #zone.zTypes == 0 then
            return  -- la zona no tiene tipos definidos, no spawneamos
        end
        chosenTypeKey = zone.zTypes[math.random(#zone.zTypes)]
    
    else
        -- MODO "global": tu lógica de densidad (mezcla total)
        local maxAllowed = Config.MaxDensity
        local highestTypes = {}
        for k, zType in pairs(Config.ZombieTypes) do
            if zType.density == maxAllowed then
                table.insert(highestTypes, k)
            end
        end

        if #highestTypes > 0 then
            chosenTypeKey = highestTypes[math.random(#highestTypes)]
        else
            local totalDensity = 0
            for k, zType in pairs(Config.ZombieTypes) do
                totalDensity = totalDensity + (zType.density or 1)
            end
            local rnd = math.random() * totalDensity
            local cumulative = 0
            for k, zType in pairs(Config.ZombieTypes) do
                cumulative = cumulative + (zType.density or 1)
                if rnd <= cumulative then
                    chosenTypeKey = k
                    break
                end
            end
        end
    end

    if not chosenTypeKey then
        return
    end

    -- Obtenemos la info final del tipo
    local zombieType = Config.ZombieTypes[chosenTypeKey]

    -- (NUEVO) Elegir nivel del zombi
    local randomLevel = math.random(Config.MinZombieLevel, Config.MaxZombieLevel)
    local levelData = Config.ZombieLevels[randomLevel]

    -- Elegir modelo aleatorio
    local model = zombieType.models[math.random(#zombieType.models)]
    RequestModel(model)
    while not HasModelLoaded(model) do 
        Wait(0)
    end

    -- Crear el zombi
    local zombie = CreatePed(4, model, spawnX, spawnY, spawnZ, 0.0, true, true)
    SetPedRelationshipGroupHash(zombie, GetHashKey(Config.ZombieRelationshipGroup))
    SetPedFleeAttributes(zombie, 0, false)
    SetBlockingOfNonTemporaryEvents(zombie, true)
    SetPedConfigFlag(zombie, 42, true)
    SetPedCombatAttributes(zombie, 46, true)
    DisablePedPainAudio(zombie, true)
    StopCurrentPlayingAmbientSpeech(zombie)
    StopPedSpeaking(zombie, true)

    playZombieSpawnAnim(zombie)

    TaskWanderStandard(zombie, 10.0, 10)
    SetPedAsEnemy(zombie, true)
    SetPedCombatAttributes(zombie, 46, false)
    SetPedFleeAttributes(zombie, 0, 0)
    SetPedCombatAbility(zombie, 0)
    SetPedCombatMovement(zombie, 0)
    SetPedCombatRange(zombie, 0)
    SetPedTargetLossResponse(zombie, 0)
    SetPedAlertness(zombie, 0)
    SetPedAccuracy(zombie, 0)

    -- Ajustar stats finales
    local baseHealth  = 200
    local baseArmor   = zombieType.armor or 0
    local baseDamage  = zombieType.damage or 10
    local baseSpeed   = zombieType.speed or 1.0

    local finalHealth = baseHealth + (levelData.extraHealth or 0)
    local finalArmor  = baseArmor  + (levelData.extraArmor  or 0)
    local finalDamage = baseDamage + (levelData.extraDamage or 0)
    local finalSpeed  = baseSpeed  + (levelData.extraSpeed  or 0)

    SetPedArmour(zombie, finalArmor)
    SetEntityMaxHealth(zombie, finalHealth)
    SetEntityHealth(zombie, finalHealth)

    zombieType.damage = finalDamage
    zombieType.speed  = finalSpeed

    -- Animación de movimiento
    local clipset = zombieType.clipsets[math.random(#zombieType.clipsets)]
    RequestAnimSet(clipset)
    while not HasAnimSetLoaded(clipset) do
        Wait(0)
    end
    SetPedMovementClipset(zombie, clipset, 1.0)

    table.insert(zombies, zombie)
    currentZombieCount = currentZombieCount + 1

    zombieHealth[zombie] = finalHealth
    zombieData[zombie] = {
        maxHealth = finalHealth,
        level     = randomLevel,
        zTypeKey  = chosenTypeKey
    }

    -- Sonido
    local soundFile = 'nui://' .. GetCurrentResourceName() .. '/sounds/' .. zombieType.sound
    local soundId = "zombie_sound_" .. tostring(zombie)
    local zCoords = GetEntityCoords(zombie)
    soundManager:PlayUrlPos(soundId, soundFile, 0.5, zCoords, true)
    soundManager:Distance(soundId, 20.0)

    -- Hilo IA
    Citizen.CreateThread(function()
        local lastKnownPlayerPos = nil
        local searching = false

        while DoesEntityExist(zombie) do
            Wait(Config.ZombieAttackInterval)
            if IsPedDeadOrDying(zombie, true) then 
                break
            end

            local zPos = GetEntityCoords(zombie)
            soundManager:Position(soundId, zPos)

            if zombieInSafeZone(zPos) then
                soundManager:Destroy(soundId)
                DeleteEntity(zombie)
                for i, z in ipairs(zombies) do
                    if z == zombie then
                        table.remove(zombies, i)
                        currentZombieCount = currentZombieCount - 1
                        break
                    end
                end
                break
            end

            local playerPed = PlayerPedId()
            local zombieCoords = zPos
            local playerCoords = GetEntityCoords(playerPed)
            local distance = #(playerCoords - zombieCoords)

            local currentHealth = GetEntityHealth(zombie) or 0
            if currentHealth < (zombieHealth[zombie] or 0) then
                zombieHealth[zombie] = currentHealth
                makeNoise(zPos, Config.AttackRadius)
            else
                zombieHealth[zombie] = currentHealth
            end            

            local seePlayer = canZombieSeePlayer(zombie, playerPed, distance)
            local noisePos, noiseRadius = GetNoisePositionIfRecent()
            local hearPlayer = false
            if noisePos and #(zombieCoords - noisePos) < noiseRadius then
                hearPlayer = true
            end

            if seePlayer then
                lastKnownPlayerPos = playerCoords

                if IsPedDeadOrDying(playerPed, true) and distance < Config.EatingDistance then
                    if not zombieData[zombie].isEating then
                        zombieData[zombie].isEating = true
                        ClearPedTasks(zombie)
                        zombieEatPlayer(zombie)
                        -- Después de 10s, detiene la "comida"
                        Citizen.CreateThread(function()
                            Citizen.Wait(10000)
                            if DoesEntityExist(zombie) then
                                ClearPedTasks(zombie)
                                TaskWanderStandard(zombie, 10.0, 10)
                                zombieData[zombie].isEating = false
                            end
                        end)
                    end
                else
                    updateZombieMovementStyle(zombie, zombieType, playerPed, distance)

                    if IsPedInAnyVehicle(playerPed, false) then
                        local vehicle = GetVehiclePedIsIn(playerPed, false)
                        local distToVehicle = #(zombieCoords - GetEntityCoords(vehicle))
                        
                        if distToVehicle < DistanceTarget then
                            TaskGoToEntity(zombie, vehicle, -1, 0.0, 1.0, 1073741824, 0)

                            if distToVehicle < VehicleAttackDistance then
                                playZombieAttack(zombie)
                                damageVehicle(vehicle)
                            end
                            
                            if Config.ZombiesCanPullOut then
                                local rand = math.random(100)
                                if rand <= Config.PullOutChance and distToVehicle < VehicleEnterDistance then
                                    pullPlayerOutOfVehicle(zombie, playerPed, vehicle, zombieType)
                
                                    Citizen.Wait(2000)
                                    if not IsPedInAnyVehicle(playerPed, false) then
                                        playZombieAttack(zombie)
                                        local health = GetEntityHealth(playerPed)
                                        SetEntityHealth(playerPed, health - zombieType.damage)
                                    else
                                        playZombieAttack(zombie)
                                        damageVehicle(vehicle)
                                    end
                                else
                                    if distToVehicle < VehicleAttackDistance then
                                        playZombieAttack(zombie)
                                        damageVehicle(vehicle)
                                        
                                        local rand = math.random(100)
                                        if rand <= zombieType.ragdollChance then
                                            local playerPed = PlayerPedId()
                                            if IsPedInAnyVehicle(playerPed, false) then
                                                ClearPedTasksImmediately(playerPed)
                                                local vehCoords = GetEntityCoords(vehicle)
                                                local offsetPos = GetOffsetFromEntityInWorldCoords(vehicle, 2.0, 0.0, 0.0)
                                                SetEntityCoords(playerPed, offsetPos.x, offsetPos.y, offsetPos.z)
                                                Wait(500)
                                            end
                                            if not IsPedInAnyVehicle(playerPed, false) then
                                                SetPedCanRagdoll(playerPed, true)
                                                SetPedToRagdoll(playerPed, 1000, 1000, 0, true, true, false)
                                            end
                                        end
                                    end
                                end
                            else
                                if distToVehicle < VehicleAttackDistance then
                                    playZombieAttack(zombie)
                                    damageVehicle(vehicle)
                                end
                            end
                        end
                    else
                        if distance <= 2.0 then
                            playZombieAttack(zombie)
    
                            local health = GetEntityHealth(playerPed)
                            SetEntityHealth(playerPed, health - zombieType.damage)
                            
                            Wait(1000)
                            updateZombieMovementStyle(zombie, zombieType, playerPed, distance)
                            
                            local rand = math.random(100)
                            if rand <= zombieType.ragdollChance then
                                SetPedCanRagdoll(playerPed, true)
                                SetPedToRagdoll(playerPed, 1000, 1000, 0, true, true, false)
                            end
                
                            if math.random(100) <= Config.Infection.chance then
                                infectionEndTime = GetGameTimer() + Config.Infection.duration
                                TriggerEvent("zombies:playerInfected")
                            end
                        elseif distance >= 2.0 then
                            if zombieType.special then
                                handleSpecialZombie(zombie, zombieType, playerPed, distance, zPos, playerCoords, zombieData[zombie])
                            end
                        end                                
                    end
                end
            elseif hearPlayer then
                lastKnownPlayerPos = noisePos
                TaskGoToCoordAnyMeans(zombie, noisePos.x, noisePos.y, noisePos.z, 1.0, 0, 0, 786603, 0)
                updateZombieMovementStyle(zombie, zombieType, playerPed, #(GetEntityCoords(playerPed) - zPos))
            elseif lastKnownPlayerPos and not searching then
                searching = true
                searchArea(zombie, lastKnownPlayerPos, Config.SearchTime)
                lastKnownPlayerPos = nil
                searching = false
            elseif not seePlayer and not hearPlayer then
                -- 🔇 Si no ve ni escucha nada por un rato, el zombi vuelve a patrullar
                if not zombieData[zombie].lostTimer then
                    zombieData[zombie].lostTimer = GetGameTimer()
                end

                if GetGameTimer() - zombieData[zombie].lostTimer > 8000 then
                    ClearPedTasks(zombie)
                    TaskWanderStandard(zombie, 10.0, 10)
                    zombieData[zombie].lostTimer = nil
                end
            else
                zombieData[zombie].lostTimer = nil
            end








            
            -- Blips de zombie
            if Config.ShowZombieBlips then
                local playerCoords = GetEntityCoords(PlayerPedId())
                local distToPlayer = #(GetEntityCoords(zombie) - playerCoords)
                if distToPlayer <= Config.ZombieBlipRadius then
                    if not zombieBlips[zombie] then
                        local blip = AddBlipForEntity(zombie)
                        SetBlipSprite(blip, Config.ZombieBlip.Sprite)
                        SetBlipColour(blip, Config.ZombieBlip.Colour)
                        SetBlipScale(blip, Config.ZombieBlip.Scale)
                        SetBlipAsShortRange(blip, false)
                        BeginTextCommandSetBlipName("STRING")
                        -- (Opcional) Añadir el nivel en el nombre: 
                        -- AddTextComponentString(Config.ZombieBlip.Name .. " [Nivel "..randomLevel.."]")
                        AddTextComponentString(Config.ZombieBlip.Name)
                        EndTextCommandSetBlipName(blip)
                        zombieBlips[zombie] = blip
                    end
                else
                    if zombieBlips[zombie] then
                        RemoveBlip(zombieBlips[zombie])
                        zombieBlips[zombie] = nil
                    end
                end
            end            
        end
        
        if zombieBlips[zombie] then
            RemoveBlip(zombieBlips[zombie])
            zombieBlips[zombie] = nil
        end

        soundManager:Destroy(soundId)
        zombieHealth[zombie] = nil
    end)
end

Citizen.CreateThread(function()
    while true do
        Wait(5000)
        spawnZombie()
    end
end)


---- 🧟 SISTEMA DE CADÁVERES ZOMBIE OPTIMIZADO ----

-- 🔹 Función genérica reutilizable para animar y procesar looteo
function StartLootingSequence(corpseID, onFinish, onCancel)
    local playerPed = PlayerPedId()

    -- 🧍‍♂️ Configuración inicial: invulnerable e invisible parcialmente
    SetEntityInvincible(playerPed, true)
    SetEntityAlpha(playerPed, 150, false)
    SetPedCanBeTargetted(playerPed, false)

    -- 🔇 Hacer que los zombies te ignoren mientras saqueas
    for _, zombie in ipairs(zombies) do
        if DoesEntityExist(zombie) then
            ClearPedTasksImmediately(zombie)
            SetPedSeeingRange(zombie, 0.0)
            SetPedHearingRange(zombie, 0.0)
            SetPedAlertness(zombie, 0)
            SetBlockingOfNonTemporaryEvents(zombie, true)
        end
    end

    -- 🎬 Animación + Progressbar
    QBCore.Functions.Progressbar("zombie_loot", "Revisando el cadáver...", 5000, false, true, {
        disableMovement = true,
        disableCarMovement = true,
        disableMouse = false,
        disableCombat = true,
    }, {
        animDict = "amb@medic@standing@kneel@enter",
        anim = "enter",
        flags = 49,
    }, {}, {}, function() -- ✅ onFinish
        ClearPedTasks(playerPed)
        SetEntityInvincible(playerPed, false)
        ResetEntityAlpha(playerPed)
        SetPedCanBeTargetted(playerPed, true)

        -- 🔊 Restaurar IA de zombies
        for _, zombie in ipairs(zombies) do
            if DoesEntityExist(zombie) then
                SetPedSeeingRange(zombie, 100.0)
                SetPedHearingRange(zombie, 100.0)
                SetPedAlertness(zombie, 1)
                SetBlockingOfNonTemporaryEvents(zombie, false)
            end
        end

        if onFinish then onFinish() end

    end, function() -- ❌ onCancel
        ClearPedTasks(playerPed)
        SetEntityInvincible(playerPed, false)
        ResetEntityAlpha(playerPed)
        SetPedCanBeTargetted(playerPed, true)

        for _, zombie in ipairs(zombies) do
            if DoesEntityExist(zombie) then
                SetPedSeeingRange(zombie, 100.0)
                SetPedHearingRange(zombie, 100.0)
                SetPedAlertness(zombie, 1)
                SetBlockingOfNonTemporaryEvents(zombie, false)
            end
        end

        if onCancel then onCancel() end
    end)
end


-- 🧟 Hilo principal de zombies muertos y loot
Citizen.CreateThread(function()
    while true do
        Wait(1000)
        local playerPed = PlayerPedId()

        for i = #zombies, 1, -1 do
            local zombie = zombies[i]
            if DoesEntityExist(zombie) and GetEntityHealth(zombie) <= 0 then
                local deadZombie = zombie
                local zCoords = GetEntityCoords(deadZombie)
                local zTypeKey = zombieData[deadZombie] and zombieData[deadZombie].zTypeKey or "default"
                local corpseID = math.random(100000, 999999)

                ZombieCorpses[corpseID] = {
                    coords = zCoords,
                    zTypeKey = zTypeKey
                }

                TriggerServerEvent('zombies:registerCorpse', corpseID, { x = zCoords.x, y = zCoords.y, z = zCoords.z }, zTypeKey)

                -- 🎯 Interacción con cadáver
                Citizen.CreateThread(function()
                    local deathTime = GetGameTimer()
                    local looted = false

                    while DoesEntityExist(deadZombie) and (GetGameTimer() - deathTime) < Config.DespawnTime do
                        Wait(0)
                        local playerCoords = GetEntityCoords(playerPed)
                        local zCoords = GetEntityCoords(deadZombie)
                        local distance = #(playerCoords - zCoords)

                        if Config.EnableZombieLoot and distance < 1.5 and not looted then
                            DrawText3D(zCoords.x, zCoords.y, zCoords.z + 1.0, "~g~[E]~w~ Lootear cadáver")

                            if IsControlJustReleased(0, Config.LootKey) then
                                looted = true

                                StartLootingSequence(corpseID, function() -- ✅ onFinish
                                    TriggerServerEvent('zombies:tryLootCorpse', corpseID)

                                    if GetResourceState("InteractSound") == "started" then
                                        TriggerServerEvent('InteractSound_SV:PlayOnSource', 'loot_pickup', 0.3)
                                    end

                                    QBCore.Functions.Notify("Has looteado el cadáver.", "success")

                                end, function() -- ❌ onCancel
                                    QBCore.Functions.Notify("Has cancelado el saqueo.", "error")
                                    looted = false
                                end)
                            end
                        end
                    end

                    -- 🧹 Limpieza del cadáver
                    if DoesEntityExist(deadZombie) then
                        DeleteEntity(deadZombie)
                    end
                end)

                -- 🗑️ Remover el zombie de la lista
                table.remove(zombies, i)

                if zombieBlips[zombie] then
                    RemoveBlip(zombieBlips[zombie])
                    zombieBlips[zombie] = nil
                end

                zombieHealth[zombie] = nil
                currentZombieCount = currentZombieCount - 1
            end
        end
    end
end)








-- ✏️ Función para texto 3D
function DrawText3D(x, y, z, text)
    SetTextScale(0.35, 0.35)
    SetTextFont(4)
    SetTextProportional(1)
    SetTextColour(255, 255, 255, 215)
    SetTextEntry("STRING")
    SetTextCentre(true)
    AddTextComponentString(text)
    SetDrawOrigin(x, y, z, 0)
    DrawText(0.0, 0.0)
    ClearDrawOrigin()
end











--------funciones extras
-- 🧟 Inteligencia mejorada de zombies: seguimiento en altura
Citizen.CreateThread(function()
    while true do
        Wait(2000) -- Actualiza cada 2 segundos para optimizar
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)
        local playerHeight = playerCoords.z

        for _, zombie in ipairs(zombies) do
            if DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) then
                local zCoords = GetEntityCoords(zombie)
                local dist = #(playerCoords - zCoords)

                if dist < 50.0 then
                    -- Detecta si el jugador está más alto que el zombie
                    local heightDiff = playerHeight - zCoords.z

                    if heightDiff > 1.8 and heightDiff < 5.0 then
                        -- 🧗 Intenta escalar o saltar hacia el jugador
                        TaskGoToCoordAnyMeans(zombie, playerCoords.x, playerCoords.y, playerCoords.z, 3.0, 0, 0, 786603, 0)
                        ClearPedTasksImmediately(zombie)
                        ApplyForceToEntity(zombie, 1, 0.0, 0.0, 4.0, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
                    elseif heightDiff <= 1.8 then
                        -- 🧟 Si está a la misma altura, ataca normalmente
                        TaskCombatPed(zombie, playerPed, 0, 16)
                    else
                        -- 🚶 Si no puede subir, rodea la posición
                        TaskGoToCoordAnyMeans(zombie, playerCoords.x, playerCoords.y, playerCoords.z, 2.0, 0, 0, 786603, 0)
                    end
                end
            end
        end
    end
end)






--hordas sincronizadas etc
-- 🧠 IA Mejorada: Hordas coordinadas + Escalada de vehículos
Citizen.CreateThread(function()
    local alertRadius = 50.0   -- Distancia para alertar a otros zombies
    local climbForce = 5.0     -- Fuerza vertical para subir a vehículos
    local scanDelay = 2000     -- Frecuencia de actualización (2 seg)

    while true do
        Wait(scanDelay)
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)

        for _, zombie in ipairs(zombies) do
            if DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) then
                local zCoords = GetEntityCoords(zombie)
                local dist = #(playerCoords - zCoords)

                if dist < 50.0 then
                    -- 🧟 Si el zombie te ve o escucha, avisa a los demás
                    local heightDiff = playerCoords.z - zCoords.z
                    if HasEntityClearLosToEntity(zombie, playerPed, 17) or dist < 15.0 then
                        -- ⚠️ ALERTA: todos los zombies cercanos se coordinan
                        for _, other in ipairs(zombies) do
                            if DoesEntityExist(other) and not IsPedDeadOrDying(other, true) then
                                local otherDist = #(GetEntityCoords(other) - zCoords)
                                if otherDist < alertRadius then
                                    TaskGoToEntity(other, playerPed, -1, 2.0, 2.5, 1073741824, 0)
                                end
                            end
                        end
                    end

                    -- 🚗 Si el jugador está sobre un vehículo, intentar escalar
                    if IsPedInAnyVehicle(playerPed, false) or heightDiff > 1.5 then
                        local veh = GetVehiclePedIsIn(playerPed, false)
                        if veh ~= 0 then
                            local vehPos = GetEntityCoords(veh)
                            local vehHeightDiff = vehPos.z - zCoords.z
                            if vehHeightDiff > 0.8 and vehHeightDiff < 4.0 then
                                ClearPedTasks(zombie)
                                ApplyForceToEntity(zombie, 1, 0.0, 0.0, climbForce, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
                                TaskGoToCoordAnyMeans(zombie, vehPos.x, vehPos.y, vehPos.z + 1.0, 3.0, 0, 0, 786603, 0)
                            end
                        else
                            -- 🧗 Si el jugador está sobre algo, intenta saltar o acercarse
                            if heightDiff > 1.5 and heightDiff < 5.0 then
                                ClearPedTasks(zombie)
                                ApplyForceToEntity(zombie, 1, 0.0, 0.0, climbForce, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
                                TaskGoToCoordAnyMeans(zombie, playerCoords.x, playerCoords.y, playerCoords.z, 2.5, 0, 0, 786603, 0)
                            end
                        end
                    else
                        -- 👣 Ataque directo o persecución normal
                        if dist < 2.5 then
                            TaskCombatPed(zombie, playerPed, 0, 16)
                        else
                            TaskGoToEntity(zombie, playerPed, -1, 2.5, 2.5, 1073741824, 0)
                        end
                    end
                end
            end
        end
    end
end)
--oleadas hordas escalera de zombies
-- 🌊 Simulación de "marea" de zombies (World War Z style)
Citizen.CreateThread(function()
    local minZombiesForWave = 6     -- cantidad mínima de zombies para crear marea
    local pushForce = 2.5           -- fuerza de empuje horizontal
    local liftForce = 6.0           -- fuerza vertical que lanza hacia arriba
    local checkInterval = 3000      -- cada 3 s analiza las hordas

    while true do
        Wait(checkInterval)
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)

        -- Buscar zombies agrupados
        local grouped = {}
        for _, zombie in ipairs(zombies) do
            if DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) then
                local dist = #(playerCoords - GetEntityCoords(zombie))
                if dist < 15.0 then
                    table.insert(grouped, zombie)
                end
            end
        end

        if #grouped >= minZombiesForWave then
            -- 🧟‍♂️ Los zombies traseros empujan a los delanteros
            for i, zombie in ipairs(grouped) do
                if DoesEntityExist(zombie) then
                    local pos = GetEntityCoords(zombie)
                    local dir = (playerCoords - pos)
                    dir = dir / #(dir)
                    local zDiff = playerCoords.z - pos.z

                    -- Solo si el jugador está más alto que ellos
                    if zDiff > 1.0 and zDiff < 6.0 then
                        local multiplier = (i / #grouped)
                        local forceZ = liftForce * multiplier
                        local forceX = dir.x * pushForce
                        local forceY = dir.y * pushForce

                        ApplyForceToEntity(zombie, 1, forceX, forceY, forceZ, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
                        TaskGoToCoordAnyMeans(zombie, playerCoords.x, playerCoords.y, playerCoords.z + 1.0, 3.0, 0, 0, 786603, 0)
                    end
                end
            end
        end
    end
end)

-----berserker
-- 💥 Horda Berserker: frenesí y atracción masiva
Citizen.CreateThread(function()
    local berserkerActive = false
    local berserkerCooldown = 30000   -- 30 s entre hordas berserker
    local lastBerserkerTime = 0

    while true do
        Wait(3000)
        local now = GetGameTimer()

        -- Detectar si hay una horda densa cerca del jugador
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)
        local nearby = {}

        for _, z in ipairs(zombies) do
            if DoesEntityExist(z) and not IsPedDeadOrDying(z, true) then
                local dist = #(playerCoords - GetEntityCoords(z))
                if dist < 20.0 then
                    table.insert(nearby, z)
                end
            end
        end

        -- Si hay muchos zombies juntos y no hay berserker activo
        if not berserkerActive and #nearby >= 8 and (now - lastBerserkerTime) > berserkerCooldown then
            berserkerActive = true
            lastBerserkerTime = now

            -- 🔊 Sonido y efecto visual
            if GetResourceState("InteractSound") == "started" then
                TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 100.0, 'zombie_roar', 0.8)
            end
            ShakeGameplayCam('SMALL_EXPLOSION_SHAKE', 0.5)
            QBCore.Functions.Notify("¡Los zombies entran en frenesí!", "error")

            -- 🌫️ Activar niebla sangrienta
            SetTimecycleModifier("REDMIST_blend")       -- Filtro rojizo
            SetTimecycleModifierStrength(0.7)
            StartScreenEffect("DrugsMichaelAliensFight", 0, true) -- efecto de cámara temblorosa/psicodélica
            SetWeatherTypeOverTime("FOGGY", 10.0)      -- cambia lentamente a niebla
            SetForcePedFootstepsTracks(true)
            SetForceVehicleTrails(true)


            -- ⚡ Aumentar atributos de los zombies de la horda
            for _, z in ipairs(nearby) do
                if DoesEntityExist(z) then
                    SetEntityMaxSpeed(z, 10.0)
                    SetPedMoveRateOverride(z, 1.5)
                    SetPedCombatAttributes(z, 46, true) -- siempre atacar
                    TaskGoToEntity(z, playerPed, -1, 1.5, 4.0, 1073741824, 0)
                end
            end

            -- 📣 Atraer zombies lejanos
            Citizen.CreateThread(function()
                local attractRadius = 200.0
                local attractTime = GetGameTimer() + 20000 -- 20 s de frenesí
                while GetGameTimer() < attractTime do
                    Wait(5000)
                    local playerPos = GetEntityCoords(PlayerPedId())
                    for _, z in ipairs(zombies) do
                        if DoesEntityExist(z) and not IsPedDeadOrDying(z, true) then
                            local dist = #(playerPos - GetEntityCoords(z))
                            if dist > 20.0 and dist < attractRadius then
                                TaskGoToCoordAnyMeans(z, playerPos.x, playerPos.y, playerPos.z, 3.0, 0, 0, 786603, 0)
                            end
                        end
                    end
                end
                berserkerActive = false
                QBCore.Functions.Notify("La horda se calma...", "success")

                -- 🌤️ Restaurar clima y efectos visuales
                ClearTimecycleModifier()
                StopAllScreenEffects()
                SetWeatherTypeOverTime("EXTRASUNNY", 10.0)
                SetForcePedFootstepsTracks(false)
                SetForceVehicleTrails(false)
            end)
        end
    end
end)



-- 🔫 Atracción y spawn de zombies por disparos
Citizen.CreateThread(function()
    local gunCooldown = 3000      -- 3 s entre detecciones de disparos
    local lastShotTime = 0
    local shotRange = 150.0       -- radio de atracción del ruido
    local hordeChance = 20        -- % de probabilidad de spawnear horda extra
    local hordeSize = {min = 3, max = 6} -- cantidad de zombies nuevos

    while true do
        Wait(100)
        local playerPed = PlayerPedId()
        if IsPedShooting(playerPed) then
            local now = GetGameTimer()
            if now - lastShotTime > gunCooldown then
                lastShotTime = now
                local coords = GetEntityCoords(playerPed)

                -- 🔊 Notificación y sonido ambiental (opcional)
                if GetResourceState("InteractSound") == "started" then
                    TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 100.0, 'gunshot_alert', 0.8)
                end
                QBCore.Functions.Notify("¡El ruido del disparo ha atraído zombies!", "error")

                -- 🧟‍♂️ Todos los zombies cercanos corren hacia el jugador
                for _, z in ipairs(zombies) do
                    if DoesEntityExist(z) and not IsPedDeadOrDying(z, true) then
                        local zCoords = GetEntityCoords(z)
                        if #(coords - zCoords) < shotRange then
                            ClearPedTasks(z)
                            TaskGoToCoordAnyMeans(z, coords.x, coords.y, coords.z, 3.5, 0, 0, 786603, 0)
                        end
                    end
                end

                -- 🎲 Probabilidad de crear una mini-horda adicional
                if math.random(100) <= hordeChance then
                    local spawnCount = math.random(hordeSize.min, hordeSize.max)
                    for i = 1, spawnCount do
                        local offset = vector3(
                            coords.x + math.random(-30, 30),
                            coords.y + math.random(-30, 30),
                            coords.z
                        )
                        TriggerServerEvent('zombies:spawnAtLocation', offset)
                    end
                    QBCore.Functions.Notify("Escuchas más gruñidos acercándose...", "error")
                end
            end
        end
    end
end)


-- 🧟 Evento de spawn local de zombies
RegisterNetEvent('zombies:client:spawnZombie', function(coords, zone)
    local model = GetHashKey("u_m_y_zombie_01") -- modelo de zombie estándar
    RequestModel(model)
    while not HasModelLoaded(model) do Wait(10) end

    local ped = CreatePed(4, model, coords.x, coords.y, coords.z, math.random(0, 360), true, true)
    SetPedRelationshipGroupHash(ped, GetHashKey("zombies"))
    SetPedAsEnemy(ped, true)
    SetPedCombatMovement(ped, 2)
    SetPedCombatRange(ped, 2)
    SetPedSeeingRange(ped, 75.0)
    SetPedHearingRange(ped, 75.0)
    SetPedAlertness(ped, 3)
    SetEntityMaxHealth(ped, 250)
    SetEntityHealth(ped, 250)
    SetPedAccuracy(ped, 15)
    SetPedIsDrunk(ped, true)
    SetPedFleeAttributes(ped, 0, false)
    SetBlockingOfNonTemporaryEvents(ped, false)
    TaskWanderStandard(ped, 10.0, 10)
    table.insert(zombies, ped)
end)







-- 🥷 Sistema de sigilo: detección dinámica según postura y ruido
Citizen.CreateThread(function()
    local stealthScanDelay = 1000
    while true do
        Wait(stealthScanDelay)
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)
        local isStealth = IsPedCrouching(playerPed) -- verdadero si va agachado
        local isRunning = IsPedRunning(playerPed)
        local isShooting = IsPedShooting(playerPed)
        local playerHeading = GetEntityHeading(playerPed)

        for _, zombie in ipairs(zombies) do
            if DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) then
                local zCoords = GetEntityCoords(zombie)
                local dist = #(playerCoords - zCoords)

                if dist < 30.0 then
                    local detectChance = 0
                    local dirToPlayer = (playerCoords - zCoords)
                    local angleToPlayer = math.deg(math.atan2(dirToPlayer.y, dirToPlayer.x))
                    local angleDiff = math.abs(angleToPlayer - GetEntityHeading(zombie))
                    if angleDiff > 180 then angleDiff = 360 - angleDiff end

                    -- 📏 Rango base
                    if dist < 5.0 then
                        detectChance = 90
                    elseif dist < 10.0 then
                        detectChance = 60
                    else
                        detectChance = 30
                    end

                    -- 🤫 Ajuste por postura
                    if isStealth then
                        detectChance = detectChance * 0.4 -- mucho menos detectable
                    elseif isRunning then
                        detectChance = detectChance * 1.5
                    end

                    -- 🔫 Disparos siempre alertan
                    if isShooting then
                        detectChance = 100
                    end

                    -- 👁️ Si el jugador está al frente, aumenta la posibilidad
                    if angleDiff < 60.0 then
                        detectChance = detectChance * 1.5
                    end

                    -- 🧠 Calcular detección
                    -- 🧠 Ajuste según el stat de sigilo del jugador
                    local stealthSkill = GetPlayerStat(PlayerId(), 22) -- 22 es el índice del "Stealth" en GTA
                    -- En GTA V, este valor va de 0 a 100
                    local stealthModifier = 1.0 - (stealthSkill / 150.0) -- cuanto más alto, menos detectable
                    detectChance = detectChance * stealthModifier

                    -- Cálculo final de detección
                    if math.random(100) < detectChance then
                        TaskGoToCoordAnyMeans(zombie, playerCoords.x, playerCoords.y, playerCoords.z, 3.0, 0, 0, 786603, 0)
                    end
                end
            end
        end
    end
end)








-- 🗡️ Muerte sigilosa avanzada: animación según arma + influencia del stat de sigilo
Citizen.CreateThread(function()
    local lastStealthKill = 0
    local stealthCooldown = 5000 -- 5 s
    local key = 38 -- "E"

    while true do
        Wait(0)
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)
        local isStealth = IsPedCrouching(playerPed)
        local now = GetGameTimer()

        if isStealth then
            for _, zombie in ipairs(zombies) do
                if DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) then
                    local zCoords = GetEntityCoords(zombie)
                    local dist = #(playerCoords - zCoords)

                    if dist < 2.0 then
                        local anglePlayer = GetEntityHeading(playerPed)
                        local angleZombie = GetEntityHeading(zombie)
                        local dirToZombie = math.abs(anglePlayer - angleZombie)
                        if dirToZombie > 180 then dirToZombie = 360 - dirToZombie end

                        if dirToZombie < 70.0 or dirToZombie > 290.0 then
                            -- Mostrar texto contextual
                            SetTextFont(4)
                            SetTextProportional(1)
                            SetTextScale(0.4, 0.4)
                            SetTextColour(255, 255, 255, 255)
                            SetTextOutline()
                            SetTextCentre(true)
                            BeginTextCommandDisplayText("STRING")
                            AddTextComponentSubstringPlayerName("[E] Muerte silenciosa")
                            EndTextCommandDisplayText(0.5, 0.92)
                            DrawRect(0.5, 0.94, 0.21, 0.045, 0, 0, 0, 150)

                            if IsControlJustReleased(0, key) and (now - lastStealthKill) > stealthCooldown then
                                lastStealthKill = now

                                -- Obtener arma actual
                                local weapon = GetSelectedPedWeapon(playerPed)
                                local animDict, animName

                                if weapon == GetHashKey("WEAPON_KNIFE") or
                                   weapon == GetHashKey("WEAPON_DAGGER") or
                                   weapon == GetHashKey("WEAPON_SWITCHBLADE") then
                                    animDict = "melee@knife@streamed_core_fps"
                                    animName = "ground_attack_on_spot"
                                elseif weapon == GetHashKey("WEAPON_MACHETE") or
                                       weapon == GetHashKey("WEAPON_BATTLEAXE") then
                                    animDict = "melee@machete@streamed_core"
                                    animName = "machete_attack"
                                elseif weapon == GetHashKey("WEAPON_UNARMED") then
                                    animDict = "misscarsteal4@actor"
                                    animName = "stumble"
                                else
                                    -- Arma genérica = apuñalamiento estándar
                                    animDict = "melee@knife@streamed_core_fps"
                                    animName = "ground_attack_on_spot"
                                end

                                RequestAnimDict(animDict)
                                while not HasAnimDictLoaded(animDict) do Wait(10) end
                                TaskPlayAnim(playerPed, animDict, animName, 8.0, -8.0, 1500, 0, 0, false, false, false)

                                -- Daño silencioso
                                Wait(500)
                                ApplyDamageToPed(zombie, 9999, false)
                                ClearPedTasksImmediately(zombie)
                                SetEntityHealth(zombie, 0)

                                -- Sonido de apuñalamiento
                                if GetResourceState("InteractSound") == "started" then
                                    TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 10.0, 'stealth_stab', 0.8)
                                end

                                QBCore.Functions.Notify("Eliminaste al zombie en silencio.", "success")
                                Wait(1500)
                            end
                        end
                    end
                end
            end
        end
    end
end)







-- 🧘 Entrenamiento pasivo de sigilo y estamina
local stealthXP = 0
local staminaXP = 0

Citizen.CreateThread(function()
    local stealthTimer, runTimer = 0, 0
    while true do
        Wait(1000)
        local ped = PlayerPedId()

        -- 🥷 Entrenamiento de sigilo
        if GetPedStealthMovement(ped) then
            -- contar si hay zombies cerca
            local playerCoords = GetEntityCoords(ped)
            local nearZombies = 0
            for _, z in ipairs(zombies) do
                if DoesEntityExist(z) and not IsPedDeadOrDying(z, true) then
                    if #(playerCoords - GetEntityCoords(z)) < 20.0 then
                        nearZombies = nearZombies + 1
                    end
                end
            end
            if nearZombies > 0 then
                stealthTimer = stealthTimer + 1
                if stealthTimer >= 30 then -- cada 30 s
                    stealthTimer = 0
                    stealthXP = stealthXP + 1
                    TriggerServerEvent('zombies:trainSkill', 'stealth', stealthXP)
                    QBCore.Functions.Notify("+1 de sigilo", "success")
                end
            end
        end

        -- 🏃 Entrenamiento de estamina
        if IsPedRunning(ped) or IsPedSprinting(ped) then
            runTimer = runTimer + 1
            if runTimer >= 60 then -- cada minuto corriendo
                runTimer = 0
                staminaXP = staminaXP + 1
                TriggerServerEvent('zombies:trainSkill', 'stamina', staminaXP)
                QBCore.Functions.Notify("+1 de resistencia", "success")
            end
        end
    end
end)

-- Aplicar efecto de estamina mejorada
RegisterNetEvent('zombies:updateStamina')
AddEventHandler('zombies:updateStamina', function(level)
    local ped = PlayerPedId()
    local multiplier = 1.0 + (level * 0.01) -- 1 % más rápido por punto
    SetRunSprintMultiplierForPlayer(PlayerId(), multiplier)
end)







-- 🎯 Barra visual de habilidades
local showSkills = false
local skillDisplayTime = 10000 -- 10 s
local stealthLevel, staminaLevel = 0, 0

RegisterNetEvent('zombies:updateSkillsDisplay', function(stealth, stamina)
    stealthLevel = stealth or stealthLevel
    staminaLevel = stamina or staminaLevel
    showSkills = true
    local displayUntil = GetGameTimer() + skillDisplayTime
    Citizen.CreateThread(function()
        while GetGameTimer() < displayUntil do
            Wait(0)
            DrawRect(0.08, 0.80, 0.14, 0.08, 0, 0, 0, 120)
            DrawSkillBar("Sigilo", stealthLevel, 0.08, 0.77, 255, 0, 0)
            DrawSkillBar("Resistencia", staminaLevel, 0.08, 0.81, 0, 255, 0)
        end
        showSkills = false
    end)
end)

-- 🔧 Dibujar barra individual
function DrawSkillBar(label, level, x, y, r, g, b)
    local width = 0.12
    local filled = width * (level / 100)
    DrawRect(x, y, width, 0.015, 50, 50, 50, 180)
    DrawRect(x - (width - filled) / 2, y, filled, 0.015, r, g, b, 220)
    SetTextFont(4)
    SetTextScale(0.3, 0.3)
    SetTextColour(255, 255, 255, 255)
    SetTextCentre(true)
    BeginTextCommandDisplayText("STRING")
    AddTextComponentSubstringPlayerName(label .. ": " .. level)
    EndTextCommandDisplayText(x, y - 0.012)
end

-- 📜 Comando manual para ver habilidades
RegisterCommand('skills', function()
    TriggerServerEvent('zombies:requestSkills')
end)


-- 🌊 Zombies nadan, flotan y salen del agua con rugido de horda
Citizen.CreateThread(function()
    local lastRoar = 0
    while true do
        Wait(2000)
        local playerPed = PlayerPedId()
        local playerCoords = GetEntityCoords(playerPed)
        local playerInWater = IsEntityInWater(playerPed)
        local playerOnLand = not playerInWater

        local zombiesEmerging = 0

        for _, zombie in ipairs(zombies) do
            if DoesEntityExist(zombie) and not IsPedDeadOrDying(zombie, true) then
                local zCoords = GetEntityCoords(zombie)
                local zombieInWater = IsEntityInWater(zombie)
                local dist = #(playerCoords - zCoords)

                -- Evitar que se ahoguen
                SetPedDiesInWater(zombie, false)

                -- Si el jugador está en el agua, que entren también
                if playerInWater and not zombieInWater and dist < 60.0 then
                    TaskGoToCoordAnyMeans(zombie, playerCoords.x, playerCoords.y, playerCoords.z, 2.0, 0, 0, 786603, 0)
                end

                -- Si ambos están en el agua, que floten y se acerquen
                if playerInWater and zombieInWater and dist < 50.0 then
                    TaskGoToCoordAnyMeans(zombie, playerCoords.x, playerCoords.y, playerCoords.z, 2.0, 0, 0, 786603, 0)
                    ApplyForceToEntity(zombie, 1, 0.0, 0.0, 0.4, 0.0, 0.0, 0.0, 0, false, true, true, false, true)
                end

                -- Si el jugador salió del agua, buscar orilla para salir
                if playerOnLand and zombieInWater then
                    local landPos = GetSafeCoordForPed(playerCoords.x, playerCoords.y, playerCoords.z, true, 16)
                    if landPos then
                        TaskGoToCoordAnyMeans(zombie, landPos.x, landPos.y, landPos.z, 2.0, 0, 0, 786603, 0)
                    else
                        TaskGoToCoordAnyMeans(zombie, playerCoords.x, playerCoords.y, playerCoords.z, 2.0, 0, 0, 786603, 0)
                    end
                end

                -- Detectar cuándo un zombie pasa del agua a tierra firme
                if not zombieInWater and dist < 30.0 and GetEntitySpeed(zombie) > 1.0 then
                    local wasInWater = DecorGetBool(zombie, "wasInWater") or false
                    if wasInWater then
                        zombiesEmerging = zombiesEmerging + 1
                        DecorSetBool(zombie, "wasInWater", false)
                    end
                elseif zombieInWater then
                    DecorSetBool(zombie, "wasInWater", true)
                end
            end
        end

        -- 🎬 Efecto visual y sonoro al emerger horda
        if zombiesEmerging >= 2 and (GetGameTimer() - lastRoar > 15000) then
            lastRoar = GetGameTimer()

            -- Sacudida de cámara
            ShakeGameplayCam("SMALL_EXPLOSION_SHAKE", 0.6)

            -- Efecto visual leve de agua y niebla
            StartScreenEffect("DrugsMichaelAliensFightIn", 3000, false)

            -- Sonido ambiente (InteractSound)
            if GetResourceState("InteractSound") == "started" then
                TriggerServerEvent('InteractSound_SV:PlayWithinDistance', 100.0, 'zombie_roar', 0.9)
            end

            -- Notificación inmersiva
            QBCore.Functions.Notify("¡Una horda emerge del agua!", "error")
        end
    end
end)


-- 🔹 Función auxiliar para obtener estadísticas del jugador
function GetPlayerStat(stat)
    local player = QBCore.Functions.GetPlayerData()
    if player and player.metadata and player.metadata.skills then
        return player.metadata.skills[stat] or 0
    end
    return 0
end













Citizen.CreateThread(function()
    local playerPed = PlayerPedId()
    local lastVehicleSpeed = 0.0
    while true do
        Wait(1000)
        playerPed = PlayerPedId()
        local coords = GetEntityCoords(playerPed)
        local isInVehicle = IsPedInAnyVehicle(playerPed, false)
        local speed = 0.0

        if isInVehicle then
            local vehicle = GetVehiclePedIsIn(playerPed, false)
            speed = GetEntitySpeed(vehicle)
        else
            speed = GetEntitySpeed(playerPed)
        end

        if not isInVehicle then
            if speed > 2.0 and not GetPedStealthMovement(playerPed) then
                makeNoise(coords, Config.FootstepsNoiseRadius)
            end
        end

        if isInVehicle and speed > Config.VehicleSpeedThreshold then
            makeNoise(coords, Config.VehicleHighSpeedNoise)
        end

        if isInVehicle then
            local speedDrop = lastVehicleSpeed - speed
            if speedDrop > Config.CollisionSpeedDrop then
                makeNoise(coords, Config.CollisionNoiseRadius)
            end
            lastVehicleSpeed = speed
        else
            lastVehicleSpeed = 0.0
        end

        if isInVehicle and IsControlPressed(0, 86) then
            makeNoise(coords, Config.ClaxonNoiseRadius)
        end
    end
end)

function getZoneCenter(zone)
    if zone.type == "circle" then
        return zone.coords
    else
        local sumX, sumY = 0,0
        for _, p in ipairs(zone.points) do
        sumX, sumY = sumX + p.x, sumY + p.y
        end
        local cx, cy = sumX/#zone.points, sumY/#zone.points
        local cz     = (zone.minZ + zone.maxZ)/2
        return vector3(cx, cy, cz)
    end
end

Citizen.CreateThread(function()
    -- RedZones
    if Config.ShowRedZoneBlips then
        for _, zone in ipairs(Config.RedZones) do
            local b = zone.blip or Config.RedZoneBlip

            if zone.type == "circle" then
                local r = AddBlipForRadius(zone.coords, zone.radius)
                SetBlipColour(r, b.colour)
                SetBlipAlpha(r, 128)
            end

            local c = getZoneCenter(zone)
            local m = AddBlipForCoord(c.x, c.y, c.z)
            SetBlipSprite(m, b.sprite)
            SetBlipColour(m, b.colour)
            SetBlipScale(m, b.scale)
            SetBlipAsShortRange(m, true)
            BeginTextCommandSetBlipName("STRING")
            AddTextComponentString(b.name)
            EndTextCommandSetBlipName(m)

            zone.blipId = m
        end
    end

    if Config.ShowSafeZoneBlips then
        for _, zone in ipairs(Config.SafeZones) do
            local b = zone.blip or Config.SafeZoneBlip

            if zone.type == "circle" then
                local r = AddBlipForRadius(zone.coords, zone.radius)
                SetBlipColour(r, b.colour)
                SetBlipAlpha(r, 128)
            end

            local c = getZoneCenter(zone)
            local m = AddBlipForCoord(c.x, c.y, c.z)
            SetBlipSprite(m, b.sprite)
            SetBlipColour(m, b.colour)
            SetBlipScale(m, b.scale)
            SetBlipAsShortRange(m, true)
            BeginTextCommandSetBlipName("STRING")
            AddTextComponentString(b.name)
            EndTextCommandSetBlipName(m)
            zone.blipId = m
        end
    end
end)

function getClosestTargetForZombie(zombie, maxRange)
    if not DoesEntityExist(zombie) then return nil end

    local zCoords = GetEntityCoords(zombie)
    local nearestPed = nil
    local nearestDist = maxRange or 50.0

    -- 1) Revisar al jugador local
    local playerPed = PlayerPedId()
    if DoesEntityExist(playerPed) and not IsPedDeadOrDying(playerPed, true) then
        local dist = #(GetEntityCoords(playerPed) - zCoords)
        if dist < nearestDist then
            nearestDist = dist
            nearestPed  = playerPed
        end
    end

    -- 2) Revisar aliados en activeAllies
    for _, allyPed in ipairs(activeAllies) do
        if DoesEntityExist(allyPed) and not IsPedDeadOrDying(allyPed, true) then
            local dist = #(GetEntityCoords(allyPed) - zCoords)
            if dist < nearestDist then
                nearestDist = dist
                nearestPed  = allyPed
            end
        end
    end

    return nearestPed, nearestDist
end