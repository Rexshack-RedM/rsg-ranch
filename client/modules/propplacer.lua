-- Copyright (C) 2026 RexShackGaming
-- SPDX-License-Identifier: GPL-3.0-or-later
-- Free software under the GNU GPL v3 or later, WITHOUT ANY WARRANTY. See LICENSE.

---------------------------------------------
-- Shared prop placement
---------------------------------------------
-- Thin wrapper over rsg-gizmo (the framework's placement gizmo) used by feed troughs,
-- water troughs and chicken coops.
--
--   StartPropPlacement(model, {
--       maxDistance = 5.0,
--       onConfirm = function(coords, heading) end,
--       onCancel = function() end, -- optional
--   })
---------------------------------------------

local placementActive = false

-- returns false if a placement is already active or onConfirm is missing
function StartPropPlacement(model, opts)
    opts = opts or {}
    if placementActive or type(opts.onConfirm) ~= 'function' or exports['rsg-gizmo']:IsActive() then
        return false
    end
    placementActive = true

    CreateThread(function()
        local ok, result = pcall(function()
            return exports['rsg-gizmo']:Place(model, { rotation = 'z', maxDistance = opts.maxDistance or Config.PropPlacementMaxDistance })
        end)
        placementActive = false

        if not ok then
            print('^1[rsg-ranch]^7 rsg-gizmo placement failed: ' .. tostring(result))
        end
        if ok and result then
            opts.onConfirm(result.coords, result.heading)
        elseif opts.onCancel then
            opts.onCancel()
        end
    end)

    return true
end

exports('StartPropPlacement', StartPropPlacement)

function IsPropPlacementActive()
    return placementActive
end

exports('IsPropPlacementActive', IsPropPlacementActive)

AddEventHandler('onResourceStop', function(resourceName)
    if GetCurrentResourceName() == resourceName and placementActive then
        exports['rsg-gizmo']:Cancel()
    end
end)
