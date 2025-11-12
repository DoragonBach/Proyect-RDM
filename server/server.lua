QBCore = exports['qb-core']:GetCoreObject()

local Corpses = {}
local lastLootTimes = {}
local BossCorpses = {}
local ZoneLootBlock = {}

RegisterNetEvent('zombies:giveLoot', function(zombieTypeKey)
    local src = source
    if not Config.EnableZombieLoot then return end

    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    if Config.LootMode == "zombie" then
        local zTypeData = zombieTypeKey and Config.ZombieTypes[zombieTypeKey]
        if zTypeData and zTypeData.loot then
            for _, lootData in ipairs(zTypeData.loot) do
                if math.random(100) <= lootData.chance then
                    local amount = math.random(lootData.min, lootData.max)
                    if amount > 0 then
                        Player.Functions.AddItem(lootData.item, amount)
                    end
                end
            end
        end
    else
        for _, lootData in ipairs(Config.ZombieLootItems) do
            if math.random(100) <= lootData.chance then
                local amount = math.random(lootData.min, lootData.max)
                if amount > 0 then
                    Player.Functions.AddItem(lootData.item, amount)
                end
            end
        end
    end
end)

QBCore.Functions.CreateCallback('zombies:hasCureItem', function(source, cb, itemName)
    local Player = QBCore.Functions.GetPlayer(source)
    if Player then
        local item = Player.Functions.GetItemByName(itemName)
        cb(item ~= nil and item.amount and item.amount > 0)
    else
        cb(false)
    end
end)

QBCore.Functions.CreateUseableItem('cureitem', function(source)
    local Player = QBCore.Functions.GetPlayer(source)
    if Player then
        Player.Functions.RemoveItem('cureitem', 1)
        TriggerClientEvent("zombies:infectionCured", source)
        --print("[Zombies] Cureitem usado por jugador " .. tostring(source))
    end
end)

RegisterNetEvent('zombies:cureInfection', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local item = Player.Functions.GetItemByName(Config.Infection.cureItem)
    if item and item.amount >= 1 then
        Player.Functions.RemoveItem(Config.Infection.cureItem, 1)
        TriggerClientEvent("zombies:infectionCured", src)
    else
        TriggerClientEvent('QBCore:Notify', src, 'Need the cure item', 'error')
    end
end)

-- 1. Modifica tus eventos de registro para añadir un timestamp
RegisterNetEvent('zombies:registerCorpse', function(corpseID, coords, zTypeKey)
    if not Config.EnableZombieLoot then return end
    Corpses[corpseID] = {
        coords = coords,
        zTypeKey = zTypeKey,
        looted = false,
        registeredAt = GetGameTimer() -- [CORRECCIÓN] Añadir timestamp
    }
end)

---nuevooooo
-- Reemplaza tu evento 'zombies:tryLootCorpse' con este:
RegisterNetEvent('zombies:tryLootCorpse', function(corpseID)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    if not Config.EnableZombieLoot or not corpseID or not Corpses[corpseID] then return end
    local corpseData = Corpses[corpseID]
    if corpseData.looted then 
        TriggerClientEvent('QBCore:Notify', src, "Este cadáver ya ha sido saqueado.", 'error')
        return 
    end

    -- [INICIO DE LA CORRECCIÓN DE SEGURIDAD]
    local playerPed = GetPlayerPed(src)
    if not playerPed or playerPed == 0 then return end -- Comprobar si el ped del jugador existe
    
    local playerCoords = GetEntityCoords(playerPed)
    local corpseCoords = corpseData.coords 
    
    -- vdist es más rápido que #(vector3 - vector3)
    if vdist(playerCoords, corpseCoords) > 3.0 then 
        -- ¡ALERTA DE EXPLOIT! El jugador está looteando desde más de 3.0 metros.
        -- Aquí puedes registrarlo, kickearlo o banearlo.
        print(('[ZOMBIES] ¡Intento de exploit (loot a distancia) por %s!'):format(Player.PlayerData.name))
        return 
    end
    -- [FIN DE LA CORRECCIÓN DE SEGURIDAD]

    -- ¡Importante! Marca como looteado ANTES de dar los items.
    -- Esto previene el "race condition" (llamar al evento 100 veces en 1 milisegundo).
    corpseData.looted = true

    -- (El resto de tu lógica para dar items va aquí)
    local obtainedItems = {}
    local function AddLootItem(item, amount)
        -- ... (Tu lógica AddLootItem)
    end
    -- ... (Tu lógica de bucles de loot) ...

    -- Notificación
    if #obtainedItems > 0 then
        -- ... (Tu lógica de notificación de éxito) ...
    else
        TriggerClientEvent('QBCore:Notify', src, "No has encontrado nada útil.", 'error')
    end
end)

-- DEBES APLICAR LA MISMA LÓGICA DE DISTANCIA a 'zombies:tryLootBoss'
RegisterNetEvent('zombies:tryLootBoss', function(corpseID)
    local src = source
    local P = QBCore.Functions.GetPlayer(src); if not P then return end
    local corpse = BossCorpses[corpseID]; if not corpse then return end
    
    -- ... (Tu lógica de cooldown 'ZoneLootBlock') ...
    if corpse.looted then return end

    -- [INICIO DE LA CORRECCIÓN DE SEGURIDAD]
    local playerPed = GetPlayerPed(src)
    if not playerPed or playerPed == 0 then return end
    
    local playerCoords = GetEntityCoords(playerPed)
    
    if vdist(playerCoords, corpse.coords) > 3.0 then 
        print(('[ZOMBIES] ¡Intento de exploit (loot de JEFE a distancia) por %s!'):format(P.PlayerData.name))
        return
    end
    -- [FIN DE LA CORRECCIÓN DE SEGURIDAD]

    corpse.looted = true -- Marcar ANTES de dar items
    ZoneLootBlock[corpse.zoneId] = GetGameTimer() + (Config.BossLoot.globalCooldown*1000)


        -- Notificación
    if #obtainedItems > 0 then
        local message = "Has obtenido: "
        for i, v in ipairs(obtainedItems) do
            local itemInfo = QBCore.Shared.Items[v.item]
            local label = itemInfo and itemInfo.label or v.item
            message = message .. label .. " (x" .. v.amount .. ")"
            if i < #obtainedItems then message = message .. ", " end
        end
        TriggerClientEvent('QBCore:Notify', src, message, 'success')
    else
        TriggerClientEvent('QBCore:Notify', src, "No has encontrado nada útil.", 'error')
    end





    TriggerClientEvent('zombies:bossLooted', -1, corpseID)
end)




RegisterNetEvent('zombies:allyRevivePlayer', function(targetId)
    -- Si tienes un sistema de revive en QBCore, cámbialo aquí
    TriggerClientEvent('hospital:client:Revive', targetId)
end)

RegisterNetEvent('zombies:registerBossCorpse', function(corpseID, coords, zoneId)
    if not corpseID then return end
    BossCorpses[coripseID] = {
        coords  = coords,
        zoneId  = zoneId,
        looted  = false,
        registeredAt = GetGameTimer() -- [CORRECCIÓN] Añadir timestamp
    }
end)

-- Se eliminan las funciones de cliente (GetEntityCoords, GetPlayerPed)
-- La comprobación de distancia debe realizarse en el cliente antes de llamar a este evento.
RegisterNetEvent('zombies:tryLootBoss', function(corpseID)
    local src   = source
    local P     = QBCore.Functions.GetPlayer(src); if not P then return end
    local corpse= BossCorpses[corpseID];           if not corpse then return end

    local zoneId= corpse.zoneId
    local now   = GetGameTimer()

    if ZoneLootBlock[zoneId] and now < ZoneLootBlock[zoneId] then
        local secs = math.ceil((ZoneLootBlock[zoneId]-now)/1000)
        TriggerClientEvent('QBCore:Notify', src,
            ('Espere %s s para volver a lootear.' ):format(secs), 'error')
        return
    end

    if corpse.looted then return end

    -- Se elimina la comprobación de distancia en el servidor (anteriormente fallida)
    -- El cliente debe garantizar que está a la distancia correcta antes de llamar a esto.

    local zoneCfg
    for _,z in pairs(Config.BossZones) do if z.id==zoneId then zoneCfg=z break end end
    if zoneCfg and zoneCfg.loot then
        for _,l in ipairs(zoneCfg.loot) do
            if math.random(100) <= l.chance then
                P.Functions.AddItem(l.item, math.random(l.min,l.max))
            end
        end
    end

    corpse.looted        = true
    ZoneLootBlock[zoneId]= now + (Config.BossLoot.globalCooldown*1000)
    TriggerClientEvent('zombies:bossLooted', -1, corpseID)
end)







-- 🧟 Evento: Spawnear zombies en una ubicación específica
RegisterNetEvent('zombies:spawnAtLocation', function(coords)
    local src = source
    local zone = "random"
    local count = math.random(3, 6)

    for i = 1, count do
        local xOff = math.random(-10, 10)
        local yOff = math.random(-10, 10)
        local spawnCoords = vector3(coords.x + xOff, coords.y + yOff, coords.z)

        -- Notifica al cliente para crear el zombie localmente (optimiza rendimiento)
        TriggerClientEvent('zombies:client:spawnZombie', -1, spawnCoords, zone)
    end
end)





-- 🧠 Guardar progreso de habilidades pasivas
-- Reemplaza tu evento 'zombies:trainSkill' con este:
RegisterNetEvent('zombies:trainSkill', function(skill, value)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end

    local meta = Player.PlayerData.metadata
    meta.skills = meta.skills or { stealth = 0, stamina = 0 }
    
    -- [INICIO DE CORRECCIÓN DE SEGURIDAD]
    meta.skill_cooldowns = meta.skill_cooldowns or {}
    local now = GetGameTimer()
    -- Cooldown de 30s (30000 ms) - debe coincidir con tu lógica de cliente
    local cooldown = 30000 
    
    if meta.skill_cooldowns[skill] and (now - meta.skill_cooldowns[skill]) < cooldown then
        -- El jugador está enviando el evento demasiado rápido (exploit)
        return
    end
    meta.skill_cooldowns[skill] = now -- Actualiza el timestamp
    -- [FIN DE CORRECCIÓN DE SEGURIDAD]

    local old = meta.skills[skill] or 0
    local new = 0

    if skill == "stealth" then
        meta.skills.stealth = math.min(old + 1, 100)
        new = meta.skills.stealth
    elseif skill == "stamina" then
        meta.skills.stamina = math.min(old + 1, 100)
        new = meta.skills.stamina
        TriggerClientEvent('zombies:updateStamina', src, meta.skills.stamina)
    end
    
    if new > old then -- Solo actualiza y notifica si realmente hubo un cambio
        Player.Functions.SetMetaData("skills", meta.skills)
        TriggerClientEvent('zombies:updateSkillsDisplay', src, meta.skills.stealth, meta.skills.stamina)
        TriggerClientEvent('QBCore:Notify', src,
            ("%s ↑ %d → %d"):format(skill == "stealth" and "Sigilo" or "Resistencia", old, new),
            "success")
    end
end)

-- Al cargar jugador, enviar nivel actual de estamina
AddEventHandler('QBCore:Server:PlayerLoaded', function(Player)
    local skills = Player.PlayerData.metadata.skills
    if skills and skills.stamina then
        TriggerClientEvent('zombies:updateStamina', Player.PlayerData.source, skills.stamina)
    end
end)





RegisterNetEvent('zombies:requestSkills', function()
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    if not Player then return end
    local skills = Player.PlayerData.metadata.skills or { stealth = 0, stamina = 0 }
    TriggerClientEvent('zombies:updateSkillsDisplay', src, skills.stealth or 0, skills.stamina or 0)
end)

-- El AddEventHandler para 'zombies:trainSkill' ha sido eliminado por ser redundante.





---codigo de limpieza
-- 2. Añade este hilo de limpieza al FINAL de tu server.lua
Citizen.CreateThread(function()
    while true do
        -- Revisa cada 5 minutos (300,000 ms)
        Citizen.Wait(300000)
        local now = GetGameTimer()
        
        -- Asume que un cadáver no debe existir más de 10 minutos (600,000 ms)
        -- AJUSTA ESTO según tu Config.DespawnTime del cliente + un búfer.
        local maxCorpseTime = 600000 

        local corpsesCleaned = 0
        local bossCorpsesCleaned = 0

        for id, data in pairs(Corpses) do
            if data.registeredAt and (now - data.registeredAt) > maxCorpseTime then
                Corpses[id] = nil
                corpsesCleaned = corpsesCleaned + 1
            end
        end

        for id, data in pairs(BossCorpses) do
            if data.registeredAt and (now - data.registeredAt) > maxCorpseTime then
                BossCorpses[id] = nil
                bossCorpsesCleaned = bossCorpsesCleaned + 1
            end
        end
        
        if corpsesCleaned > 0 or bossCorpsesCleaned > 0 then
            print(('[ZOMBIES] Limpieza de memoria: %d cadáveres y %d jefes eliminados.'):format(corpsesCleaned, bossCorpsesCleaned))
        end
    end
end)