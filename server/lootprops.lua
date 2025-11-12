QBCore = exports['qb-core']:GetCoreObject()

-- Reemplaza tu evento 'zombies:lootProp' con este:
RegisterNetEvent("zombies:lootProp", function(propName)
    local src = source
    local Player = QBCore.Functions.GetPlayer(src)
    local lootData = Config.PropLoot[propName]
    if not Player or not lootData then return end

    local totalItems = math.random(lootData.globalMin, lootData.globalMax)
    local itemsGiven = 0

    for _, itemData in ipairs(lootData.items) do
        if itemsGiven >= totalItems then break end

        if math.random(100) <= itemData.chance then
            local amount = math.random(itemData.min, itemData.max)
            if amount > 0 then
                -- [INICIO DE CORRECCIÓN DE CONSISTENCIA]
                -- Se elimina la dependencia de 'ox_inventory'.
                -- Player.Functions.AddItem devuelve 'true' si se añadió
                -- y 'false' si no hay espacio.
                if Player.Functions.AddItem(itemData.item, amount) then
                    itemsGiven = itemsGiven + 1
                else
                    -- Opcional: Notificar al jugador que está lleno
                    TriggerClientEvent('QBCore:Notify', src, "No tienes más espacio en el inventario", 'error')
                    break -- Salir del bucle si está lleno
                end
                -- [FIN DE CORRECCIÓN DE CONSISTENCIA]
            end
        end
    end
    -- Aquí puedes añadir una notificación de éxito si itemsGiven > 0
end)
