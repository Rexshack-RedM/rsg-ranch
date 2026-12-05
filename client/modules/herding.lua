-- Copyright (C) 2026 RexShackGaming
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Free software under the GNU GPL v3 or later, WITHOUT ANY WARRANTY. See LICENSE.

local RSGCore = exports['rsg-core']:GetCoreObject()
local herdingActive = false
local herdedAnimals = {} -- [animalId] = { entity, lastTarget }
local herdingGeneration = 0 -- bumped on every start/stop so an old control loop exits
local selectedAnimals = {} -- [animalId] = animal data, for individual selection

local function CountKeys(tbl)
    local count = 0
    for _ in pairs(tbl) do count = count + 1 end
    return count
end

-- same rules for the command, the keybind, the menu event and the ranch UI button
local function CanHerd()
    local function deny(title, description)
        RSGCore.Functions.Notify({ title = locale(title), description = description, type = 'error' })
        return false
    end

    if not Config.HerdingEnabled then return deny('cl_herding_title_1', locale('cl_herding_description_2')) end

    local PlayerData = RSGCore.Functions.GetPlayerData()
    if not PlayerData or not PlayerData.job then return false end

    local isRancher = false
    for _, ranchData in pairs(Config.RanchLocations) do
        if PlayerData.job.name == ranchData.jobaccess then
            isRancher = true
            break
        end
    end
    if not isRancher then return deny('cl_herding_title_3', locale('cl_herding_description_4')) end

    -- Trainees (grade 0) cannot herd - it becomes available once promoted to Ranch Hand
    if PlayerData.job.grade and PlayerData.job.grade.level < 1 then
        return deny('cl_herding_title_5', locale('cl_herding_description_6'))
    end

    if Config.RequireHerdingTool and not RSGCore.Functions.HasItem(Config.HerdingTool, 1) then
        return deny('cl_herding_title_7', locale('cl_herding_description_8'):format(Config.HerdingTool))
    end

    return true
end

---------------------------------------------
-- herding command
---------------------------------------------
RegisterCommand('herd', function()
    TriggerEvent('rsg-ranch:client:openHerdingMenu')
end, false)

---------------------------------------------
-- herding menu
---------------------------------------------
RegisterNetEvent('rsg-ranch:client:openHerdingMenu', function()
    -- an active session can always be stopped, even if the tool or job has since changed
    if not herdingActive and not CanHerd() then return end

    if herdingActive then
        Menu.registerContext({
            id = 'herding_active_menu',
            title = locale('cl_herding_title_9'),
            options = {
                {
                    title = locale('cl_herding_title_10'),
                    description = locale('cl_herding_description_11'):format(CountKeys(herdedAnimals)),
                    event = 'rsg-ranch:client:stopHerding'
                },
                {
                    title = locale('cl_herding_title_12'),
                    description = locale('cl_herding_description_13'):format(CountKeys(herdedAnimals)),
                    disabled = true
                }
            }
        })
        Menu.showContext('herding_active_menu')
    else
        local options = {
            {
                title = locale('cl_herding_title_14'),
                description = locale('cl_herding_description_15'):format(Config.HerdingDistance),
                event = 'rsg-ranch:client:startDistanceHerding'
            },
            {
                title = locale('cl_herding_title_16'),
                description = locale('cl_herding_description_17'),
                event = 'rsg-ranch:client:showTypeMenu',
                arrow = true
            }
        }
        
        -- Add individual selection option if enabled
        if Config.IndividualSelectionEnabled then
            table.insert(options, {
                title = locale('cl_herding_title_18'),
                description = locale('cl_herding_description_19'),
                event = 'rsg-ranch:client:showIndividualSelectionMenu',
                arrow = true
            })
        end
        
        Menu.registerContext({
            id = 'herding_menu',
            title = locale('cl_herding_title_20'),
            options = options
        })
        Menu.showContext('herding_menu')
    end
end)

---------------------------------------------
-- animal type selection menu
---------------------------------------------
RegisterNetEvent('rsg-ranch:client:showTypeMenu', function()
    local nearbyAnimals = GetNearbyAnimals()
    local animalTypes = {}
    local typeCounts = {}
    
    -- Count animals by type
    for _, animalData in pairs(nearbyAnimals) do
        local model = animalData.model
        if not animalTypes[model] then
            animalTypes[model] = true
            typeCounts[model] = 0
        end
        typeCounts[model] = typeCounts[model] + 1
    end
    
    local options = {}
    for model, _ in pairs(animalTypes) do
        local displayName = GetAnimalDisplayName(model)
        table.insert(options, {
            title = locale('cl_herding_title_21'):format(displayName),
            description = locale('cl_herding_description_22'):format(typeCounts[model], displayName),
            event = 'rsg-ranch:client:startTypeHerding',
            args = { animalType = model }
        })
    end
    
    if #options == 0 then
        table.insert(options, {
            title = locale('cl_herding_title_23'),
            description = locale('cl_herding_description_24'),
            disabled = true
        })
    end
    
    Menu.registerContext({
        id = 'herding_type_menu',
        title = locale('cl_herding_title_25'),
        menu = 'herding_menu',
        options = options
    })
    Menu.showContext('herding_type_menu')
end)

---------------------------------------------
-- individual animal selection menu
---------------------------------------------
RegisterNetEvent('rsg-ranch:client:showIndividualSelectionMenu', function()
    local nearbyAnimals = GetNearbyAnimals()
    
    if #nearbyAnimals == 0 then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_26'), description = locale('cl_herding_description_27'), type = 'error' })
        return
    end
    
    local options = {}
    
    -- Add header option showing current selection
    local selectedCount = CountKeys(selectedAnimals)
    
    table.insert(options, {
        title = locale('cl_herding_title_28'):format(selectedCount),
        description = locale('cl_herding_description_29'):format(selectedCount),
        disabled = true
    })
    
    if selectedCount > 0 then
        table.insert(options, {
            title = locale('cl_herding_title_30'),
            description = locale('cl_herding_description_31'):format(selectedCount),
            event = 'rsg-ranch:client:startSelectedHerding'
        })
        
        table.insert(options, {
            title = locale('cl_herding_title_32'),
            description = locale('cl_herding_description_33'),
            event = 'rsg-ranch:client:clearAnimalSelection'
        })
        
        table.insert(options, {
            title = locale('cl_herding_title_34'),
            disabled = true
        })
    end
    
    -- Add individual animals
    for i, animalData in ipairs(nearbyAnimals) do
        local isSelected = selectedAnimals[animalData.id] ~= nil
        local displayName = GetAnimalDisplayName(animalData.model)
        local distance = math.floor(animalData.distance * 10) / 10
        
        local statusIcon = isSelected and '✅' or '⬜'
        local statusText = isSelected and locale('cl_herding_selected') or locale('cl_herding_not_selected')
        
        -- Build description based on config
        local description = locale('cl_herding_description_35')
        if Config.ShowAnimalDistance then
            description = locale('cl_herding_description_36'):format(distance, description)
        end
        
        table.insert(options, {
            title = locale('cl_herding_title_37'):format(statusIcon, displayName, i, statusText),
            description = description,
            event = 'rsg-ranch:client:toggleAnimalSelection',
            args = { 
                animalData = animalData,
                animalIndex = i
            }
        })
    end
    
    Menu.registerContext({
        id = 'herding_individual_menu',
        title = locale('cl_herding_title_38'),
        menu = 'herding_menu',
        options = options
    })
    Menu.showContext('herding_individual_menu')
end)

---------------------------------------------
-- toggle animal selection
---------------------------------------------
RegisterNetEvent('rsg-ranch:client:toggleAnimalSelection', function(data)
    local animalData = data.animalData
    local animalId = animalData.id
    
    if selectedAnimals[animalId] then
        -- Deselect animal
        selectedAnimals[animalId] = nil
        RSGCore.Functions.Notify({ 
            title = locale('cl_herding_title_39'), 
            description = locale('cl_herding_description_40'):format(GetAnimalDisplayName(animalData.model)),
            type = 'inform'
        })
    else
        -- Check if we've reached the maximum
        local selectedCount = CountKeys(selectedAnimals)
        
        if selectedCount >= Config.HerdingMaxAnimals then
            RSGCore.Functions.Notify({ 
                title = locale('cl_herding_title_41'), 
                description = locale('cl_herding_description_42'):format(Config.HerdingMaxAnimals),
                type = 'error'
            })
            TriggerEvent('rsg-ranch:client:showIndividualSelectionMenu') -- Refresh menu
            return
        end
        
        -- Select animal
        selectedAnimals[animalId] = animalData
        RSGCore.Functions.Notify({ 
            title = locale('cl_herding_title_43'), 
            description = locale('cl_herding_description_44'):format(GetAnimalDisplayName(animalData.model)),
            type = 'success'
        })
    end
    
    -- Refresh the menu to show updated selection
    TriggerEvent('rsg-ranch:client:showIndividualSelectionMenu')
end)

---------------------------------------------
-- clear animal selection
---------------------------------------------
RegisterNetEvent('rsg-ranch:client:clearAnimalSelection', function()
    local clearedCount = CountKeys(selectedAnimals)
    
    selectedAnimals = {}
    
    RSGCore.Functions.Notify({ 
        title = locale('cl_herding_title_45'), 
        description = locale('cl_herding_description_46'):format(clearedCount),
        type = 'inform'
    })
    
    -- Refresh the menu
    TriggerEvent('rsg-ranch:client:showIndividualSelectionMenu')
end)

---------------------------------------------
-- start herding selected animals
---------------------------------------------
RegisterNetEvent('rsg-ranch:client:startSelectedHerding', function()
    if herdingActive then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_47'), description = locale('cl_herding_description_48'), type = 'error' })
        return
    end
    
    local selectedCount = 0
    local selectedList = {}
    for animalId, animalData in pairs(selectedAnimals) do
        -- Verify animal still exists and is nearby
        if DoesEntityExist(animalData.entity) then
            local playerPos = GetEntityCoords(PlayerPedId())
            local animalPos = GetEntityCoords(animalData.entity)
            local distance = #(playerPos - animalPos)
            
            if distance <= Config.HerdingDistance * Config.SelectionRangeMultiplier then
                table.insert(selectedList, animalData)
                selectedCount = selectedCount + 1
            end
        end
    end
    
    if selectedCount == 0 then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_49'), description = locale('cl_herding_description_50'), type = 'error' })
        selectedAnimals = {} -- Clear invalid selections
        return
    end
    
    -- Clear selection after starting herding
    selectedAnimals = {}
    
    StartHerding(selectedList, 'selected')
end)

---------------------------------------------
-- start distance-based herding
---------------------------------------------
RegisterNetEvent('rsg-ranch:client:startDistanceHerding', function()
    if herdingActive then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_51'), description = locale('cl_herding_description_52'), type = 'error' })
        return
    end
    
    local nearbyAnimals = GetNearbyAnimals()
    if #nearbyAnimals == 0 then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_53'), description = locale('cl_herding_description_54'), type = 'error' })
        return
    end
    
    if #nearbyAnimals > Config.HerdingMaxAnimals then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_55'), description = locale('cl_herding_description_56'):format(#nearbyAnimals, Config.HerdingMaxAnimals), type = 'error' })
        return
    end
    
    StartHerding(nearbyAnimals, 'distance')
end)

---------------------------------------------
-- start type-based herding
---------------------------------------------
RegisterNetEvent('rsg-ranch:client:startTypeHerding', function(data)
    if herdingActive then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_57'), description = locale('cl_herding_description_58'), type = 'error' })
        return
    end
    
    local nearbyAnimals = GetNearbyAnimals()
    local filteredAnimals = {}
    
    for _, animalData in pairs(nearbyAnimals) do
        if animalData.model == data.animalType then
            table.insert(filteredAnimals, animalData)
        end
    end
    
    if #filteredAnimals == 0 then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_59'), description = locale('cl_herding_description_60'), type = 'error' })
        return
    end
    
    if #filteredAnimals > Config.HerdingMaxAnimals then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_61'), description = locale('cl_herding_description_62'):format(#filteredAnimals, Config.HerdingMaxAnimals), type = 'error' })
        return
    end
    
    StartHerding(filteredAnimals, 'type')
end)

---------------------------------------------
-- stop herding
---------------------------------------------
RegisterNetEvent('rsg-ranch:client:stopHerding', function()
    if not herdingActive then return end

    herdingActive = false
    herdingGeneration = herdingGeneration + 1

    local animalIds = {}
    for animalId, animalInfo in pairs(herdedAnimals) do
        animalIds[#animalIds + 1] = animalId
        if DoesEntityExist(animalInfo.entity) then
            ClearPedTasks(animalInfo.entity)
            local pos = GetEntityCoords(animalInfo.entity)
            TriggerServerEvent('rsg-ranch:server:saveAnimalPosition', animalId, pos.x, pos.y, pos.z, GetEntityHeading(animalInfo.entity))
        end
    end

    if Config.TransportMode then
        TriggerEvent('rsg-ranch:client:setAnimalTransporting', animalIds, false)
    end

    herdedAnimals = {}
    selectedAnimals = {}

    RSGCore.Functions.Notify({
        title = locale('cl_herding_title_63'),
        description = locale('cl_herding_description_64'):format(#animalIds),
        type = 'success'
    })
end)

---------------------------------------------
-- core herding functions
---------------------------------------------
-- spawned animals of the player's own ranch within herding range, closest first
function GetNearbyAnimals()
    local playerPos = GetEntityCoords(PlayerPedId())
    local PlayerData = RSGCore.Functions.GetPlayerData()
    local ranchid = PlayerData and PlayerData.job and PlayerData.job.name
    local nearbyAnimals = {}

    for _, animalData in ipairs(GetAnimalDataCache()) do
        if animalData.animalid and animalData.ranchid == ranchid then
            local entity = GetAnimalEntityById(animalData.animalid)
            if entity and DoesEntityExist(entity) then
                local position = GetEntityCoords(entity)
                local distance = #(playerPos - position)
                if distance <= Config.HerdingDistance then
                    nearbyAnimals[#nearbyAnimals + 1] = {
                        id = animalData.animalid,
                        entity = entity,
                        model = animalData.model,
                        distance = distance
                    }
                end
            end
        end
    end

    table.sort(nearbyAnimals, function(a, b) return a.distance < b.distance end)
    return nearbyAnimals
end

local HerdTypeLocale = { distance = 'cl_herding_type_nearby', selected = 'cl_herding_type_selected', type = 'cl_herding_type_group' }

local function UpdateHerdingMovement()
    local ped = PlayerPedId()
    local playerPos = GetEntityCoords(ped)
    local playerMoving = GetEntitySpeed(ped) > 0.1

    local index = 0
    for animalId, info in pairs(herdedAnimals) do
        if DoesEntityExist(info.entity) and not IsPedDeadOrDying(info.entity, true) then
            index = index + 1
            -- spread the animals around the player
            local angle = math.rad(index * 60)
            local followDistance = Config.HerdingFollowDistance + (index * 0.5)
            local target = vector3(
                playerPos.x + math.cos(angle) * followDistance,
                playerPos.y + math.sin(angle) * followDistance,
                playerPos.z
            )

            -- a ped only obeys tasks from the client that controls it
            if not NetworkHasControlOfEntity(info.entity) then
                NetworkRequestControlOfEntity(info.entity)
            elseif playerMoving or #(GetEntityCoords(info.entity) - target) > followDistance * 2 then
                -- only re-task when the target has really moved, re-tasking every tick stalls the ped
                if not info.lastTarget or #(info.lastTarget - target) > 1.5 or GetEntitySpeed(info.entity) < 0.1 then
                    info.lastTarget = target
                    TaskGoToCoordAnyMeans(info.entity, target.x, target.y, target.z, Config.HerdingSpeed, 0, false, 786603, 0xbf800000)
                end
            end
        else
            herdedAnimals[animalId] = nil
            if Config.TransportMode then
                TriggerEvent('rsg-ranch:client:setAnimalTransporting', animalId, false)
            end
        end
    end

    if next(herdedAnimals) == nil then
        TriggerEvent('rsg-ranch:client:stopHerding')
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_71'), description = locale('cl_herding_description_72'), type = 'inform' })
    end
end

function StartHerding(animals, herdType)
    herdingActive = true
    herdingGeneration = herdingGeneration + 1
    local generation = herdingGeneration
    local endsAt = GetGameTimer() + (Config.HerdingTimeout * 1000)
    herdedAnimals = {}

    local animalIds = {}
    for _, animalData in pairs(animals) do
        herdedAnimals[animalData.id] = { entity = animalData.entity }
        animalIds[#animalIds + 1] = animalData.id
        NetworkRequestControlOfEntity(animalData.entity)
    end

    -- keep them spawned while herded, whatever the distance
    if Config.TransportMode then
        TriggerEvent('rsg-ranch:client:setAnimalTransporting', animalIds, true)
    end

    RSGCore.Functions.Notify({
        title = locale('cl_herding_title_65'),
        description = locale('cl_herding_description_66'):format(#animalIds, locale(HerdTypeLocale[herdType])),
        type = 'success',
        duration = 5000
    })
    RSGCore.Functions.Notify({
        title = locale('cl_herding_title_69'),
        description = locale('cl_herding_description_70'),
        type = 'inform',
        duration = 8000
    })

    CreateThread(function()
        while herdingActive and generation == herdingGeneration do
            if GetGameTimer() >= endsAt then
                TriggerEvent('rsg-ranch:client:stopHerding')
                RSGCore.Functions.Notify({ title = locale('cl_herding_title_67'), description = locale('cl_herding_description_68'), type = 'inform' })
                break
            end
            UpdateHerdingMovement()
            Wait(500)
        end
    end)
end

---------------------------------------------
-- cleanup on resource stop
---------------------------------------------
AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() ~= resourceName then return end
    if herdingActive then
        TriggerEvent('rsg-ranch:client:stopHerding')
    end
    -- Clear any pending selections
    selectedAnimals = {}
end)

-- Additional selection management commands
RegisterCommand('herdselectstatus', function()
    if not Config.HerdingEnabled or not Config.IndividualSelectionEnabled then return end
    
    local selectedCount = CountKeys(selectedAnimals)
    
    if selectedCount == 0 then
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_73'), description = locale('cl_herding_description_74'), type = 'inform' })
    else
        RSGCore.Functions.Notify({ 
            title = locale('cl_herding_title_75'), 
            description = locale('cl_herding_description_76'):format(selectedCount),
            type = 'inform',
            duration = 3000
        })
    end
end, false)

RegisterCommand('herdclear', function()
    if not Config.HerdingEnabled or not Config.IndividualSelectionEnabled then return end
    
    local clearedCount = CountKeys(selectedAnimals)
    
    if clearedCount > 0 then
        selectedAnimals = {}
        RSGCore.Functions.Notify({ 
            title = locale('cl_herding_title_77'), 
            description = locale('cl_herding_description_78'):format(clearedCount),
            type = 'success'
        })
    else
        RSGCore.Functions.Notify({ title = locale('cl_herding_title_79'), description = locale('cl_herding_description_80'), type = 'inform' })
    end
end, false)

-- Optional rebindable key (rsg-core RegisterKey, rsg-core 3.5.0+): the key runs /herd, so the
-- CanHerd checks still apply. Empty Config.HerdingKey = unbound until the player binds it.
if Config.HerdingKey ~= nil then
    RSGCore.Functions.RegisterKey('rsgranch_herd', locale('cl_herding_key'), Config.HerdingKey, function()
        ExecuteCommand('herd')
    end)
end
