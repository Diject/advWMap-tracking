local playerRef = require("openmw.self")
local types = require("openmw.types")
local async = require("openmw.async")
local util = require("openmw.util")
local core = require("openmw.core")
local ui = require("openmw.ui")
local I = require("openmw.interfaces")

local commonData = require("scripts.advanced_world_map_tracking.common")
local stringLib = require("scripts.advanced_world_map_tracking.utils.string")
local tableLib = require("scripts.advanced_world_map_tracking.utils.table")
local config = require("scripts.advanced_world_map_tracking.config.configLib")

local l10n = core.l10n(commonData.l10nKey)

local advWMap = I.AdvancedWorldMap
local advWMap_tracking = I.AdvWMap_tracking


local isContainer = types.Container.objectIsInstance
local effects = types.Actor.activeEffects(playerRef)
local aiStats = types.Actor.stats.ai

local enchantmentTypes = {
    [types.Armor] = 3,
    [types.Clothing] = 2,
    [types.Weapon] = 4,
    [types.Book] = 1,
}


---@type table<string, any> by marker id
local detectVendorsMarkers = {}


local effectData
effectData = {
    ["detectAnimal"] = {
        effect = "detectAnimal",
        types = {"Creature"},
        icon = commonData.detectTexture,
        cfg = config.data.spDetection.animal,
        alive = true,
        tooltipEvent = false,
        markerId = nil,
        lastMagnitude = 0,
    },
    ["detectNPC"] = {
        effect = "detectAnimal",
        types = {"NPC"},
        icon = commonData.detectTexture,
        cfg = config.data.spDetection.animal,
        colorId = "npcColor",
        isEnabled = function ()
            return config.data.spDetection.animal.enabled and config.data.spDetection.animal.detectNPC
        end,
        alive = true,
        tooltipEvent = false,
        markerId = nil,
        lastMagnitude = 0,
    },
    ["detectEnemy"] = {
        effect = "detectAnimal",
        types = {"NPC", "Creature"},
        icon = commonData.detectTexture,
        cfg = config.data.spDetection.animal,
        priority = 0.5,
        colorId = "enemyColor",
        alive = true,
        active = true,
        tooltipEvent = false,
        markerId = nil,
        lastMagnitude = 0,
        isEnabled = function ()
            return config.data.spDetection.animal.enabled and config.data.spDetection.animal.detectEnemy
        end,
        validFunc = function (marker, template, object)
            if not object then return false end

            return config.data.spDetection.animal.detectNPC or object.type == types.Creature
        end,
        func = function (marker, template, object)
            if not object then return false end

            local isEnemy = aiStats.fight(object).modified > 80

            return isEnemy
        end
    },
    ["detectVendors"] = {
        effect = "detectAnimal",
        types = {"NPC", "Creature"},
        icon = commonData.detectTexture,
        cfg = config.data.spDetection.animal,
        priority = 0.5,
        colorId = "enemyColor",
        alive = true,
        active = true,
        tooltipEvent = false,
        markerId = nil,
        lastMagnitude = 0,
        markers = detectVendorsMarkers,
        isEnabled = function ()
            return config.data.spDetection.animal.enabled and config.data.spDetection.animal.detectVendors
        end,
        validFunc = function (marker, template, object)
            if not object then return false end

            local record = object.type.record(object.recordId)
            if not record then return false end

            local services = record.servicesOffered
            local texturePath

            if record.travelDestinations and record.travelDestinations[1] and services and services["Travel"] then
                texturePath = commonData.travelTexture
            elseif services then
                if services["Spells"] or services["Spellmaking"] or services["Enchanting"] then
                    texturePath = commonData.spellsTexture
                elseif services["Training"] then
                    texturePath = commonData.trainerTexture
                elseif services["Barter"] then
                    texturePath = commonData.vendorTexture
                elseif services["Repair"] then
                    texturePath = commonData.repairTexture
                end
            end

            if texturePath then
                local cfg = config.data.spDetection.animal
                local markerId
                markerId = advWMap_tracking.addMarker{
                    template = {
                        path = texturePath,
                        size = util.vector2(config.data.spDetection.markerSize, config.data.spDetection.markerSize) * 1.25,
                        anchor = util.vector2(0.5, 0.5),
                        color = cfg.npcColor,
                        tText = "@name@",
                    },
                    objects = {object},
                    priority = 1,
                    alive = true,
                    active = true,
                    distance = cfg.distanceMul < 10 and effectData.detectVendors.lastMagnitude * 22.1 * cfg.distanceMul or nil,
                    onUpdate = function (_, _, obj)
                        if not markerId then return end

                        if not obj:isValid() or effectData.detectVendors.lastMagnitude <= 0 then
                            advWMap_tracking.removeMarker(markerId)
                            detectVendorsMarkers[markerId] = nil
                        end
                    end,
                }
                if markerId then
                    detectVendorsMarkers[markerId] = true
                end
            end

            return false
        end,
    },
    ["detectKey"] = {
        effect = "detectKey",
        types = {"Miscellaneous"},
        icon = commonData.detectTexture,
        cfg = config.data.spDetection.key,
        tooltipEvent = true,
        markerId = nil,
        lastMagnitude = 0,
        cache = {},
        func = function (marker, template, object)
            if not object then return false end

            local tm = core.getSimulationTime()
            local cache = marker.userData.cache[object.id]
            if not cache then cache = {} end
            if (cache[1] or 0) > tm then
                return cache[2]
            end
            marker.userData.cache[object.id] = cache
            cache[1] = tm + 3 + math.random() * 2

            if object.recordId:find("^key_") then
                cache[2] = true
                return true
            end

            cache[2] = false

            return false
        end
    },
    ["detectActorKey"] = {
        effect = "detectKey",
        types = {"Creature", "NPC", "Container"},
        icon = commonData.detectTexture,
        cfg = config.data.spDetection.key,
        tooltipEvent = true,
        active = true,
        markerId = nil,
        lastMagnitude = 0,
        cache = {},
        validFunc = function (marker, template, object)
            if not object then return false end

            if isContainer(object) and object.type.record(object).isOrganic then
                return false
            end

            return true
        end,
        func = function (marker, template, object)
            if not object then return false end

            local tm = core.getSimulationTime()
            local cache = marker.userData.cache[object.id]
            if not cache then cache = {} end
            if (cache[1] or 0) > tm then
                return cache[2]
            end
            marker.userData.cache[object.id] = cache
            cache[1] = tm + 3 + math.random() * 2

            if not object.type.inventory then return false end

            local inventory = object.type.inventory(object)
            for _, item in pairs(inventory:getAll(types.Miscellaneous)) do
                if item.recordId:find("^key_") then
                    cache[2] = true
                    return true
                end
            end

            cache[2] = false
            return false
        end
    },
    ["detectEnchantment"] = {
        effect = "detectEnchantment",
        types = {"Armor", "Clothing", "Weapon", "Book"},
        icon = commonData.detectTexture,
        cfg = config.data.spDetection.enchantment,
        priority = 1,
        tooltipEvent = true,
        markerId = nil,
        lastMagnitude = 0,
        cache = {},
        func = function (marker, template, object)
            if not object then return false end

            local tm = core.getSimulationTime()
            local cache = marker.userData.cache[object.id]
            if not cache then cache = {} end
            if (cache[1] or 0) > tm then
                return cache[2]
            end
            marker.userData.cache[object.id] = cache
            cache[1] = tm + 3 + math.random() * 2

            local record = object.type.record(object.recordId)
            if record and record.enchant then
                cache[2] = true
                return true
            end

            cache[2] = false
            return false
        end
    },

    ["detectActorEnchantment"] = {
        effect = "detectEnchantment",
        types = {"Creature", "NPC", "Container"},
        icon = commonData.detectTexture,
        cfg = config.data.spDetection.enchantment,
        priority = 1,
        tooltipEvent = true,
        active = true,
        markerId = nil,
        lastMagnitude = 0,
        cache = {},
        validFunc = function (marker, template, object)
            if not object then return false end

            if isContainer(object) and object.type.record(object).isOrganic then
                return false
            end

            return true
        end,
        func = function (marker, template, object)
            if not object then return false end

            local tm = core.getSimulationTime()
            local cache = marker.userData.cache[object.id]
            if not cache then cache = {} end
            if (cache[1] or 0) > tm then
                return cache[2]
            end
            marker.userData.cache[object.id] = cache
            cache[1] = tm + 3 + math.random() * 2

            local inventoryFunc = object.type.inventory or object.type.content
            if inventoryFunc then
                local inventory = inventoryFunc(object)
                for tp, _ in pairs(enchantmentTypes) do
                    for _, item in pairs(inventory:getAll(tp)) do
                        local record = item.type.record(item.recordId)
                        if record and record.enchant then
                            cache[2] = true
                            return true
                        end
                    end
                end

                cache[2] = false
                return false
            end

            cache[2] = false
            return false
        end
    },
}


local function processEffData(data)
    if data.isEnabled and not data.isEnabled() or not data.cfg.enabled then
            if data.markerId then
                advWMap_tracking.removeMarker(data.markerId)
                data.markerId = nil
                data.cache = {}
            end
            return
        end

        local eff = effects:getEffect(data.effect)
        local magnitude = eff.magnitude

        if magnitude == data.lastMagnitude then return end

        if data.markerId then
            advWMap_tracking.removeMarker(data.markerId)
            data.markerId = nil
            data.cache = {}
            if data.markers then
                for mId, _ in pairs(data.markers) do
                    advWMap_tracking.removeMarker(mId)
                    data.markers[mId] = nil
                end
            end
        end

        if magnitude > 0 then
            data.markerId = advWMap_tracking.addMarker{
                template = {
                    path = data.icon,
                    pathA = data.iconA,
                    pathB = data.iconB,
                    size = data.size or util.vector2(config.data.spDetection.markerSize, config.data.spDetection.markerSize),
                    anchor = data.anchor or util.vector2(0.5, 0.5),
                    color = data.colorId and data.cfg[data.colorId] or data.cfg.color,
                    tText = "@name@",
                    tEvent = data.tooltipEvent,
                },
                types = data.types,
                priority = data.priority,
                alive = data.alive,
                active = data.active,
                distance = data.cfg.distanceMul < 10 and magnitude * 22.1 * data.cfg.distanceMul or nil,
                userData = data,
                isVisibleFn = data.func,
                objValidateFn = data.validFunc,
            }
        else
            data.cache = {}
        end

        data.lastMagnitude = magnitude
end


local function func()
    for _, data in pairs(effectData) do
        processEffData(data)
    end

    async:newUnsavableSimulationTimer(0.25, func)
end


local function init()
    ---@type AdvancedWorldMap.Interface
    advWMap = I.AdvancedWorldMap
    advWMap_tracking = I.AdvWMap_tracking

    if not advWMap or not advWMap_tracking then
        print("AdvancedWorldMap interface not found")
        return
    end

    local events = advWMap.events

    ---@param e AdvancedWorldMap.Event.onTrackingTooltipShowEvent
    events.registerHandler("onTrackingTooltipShow", function (e)

        local object = e.object
        if not object then return end

        if effectData.detectActorEnchantment.markerId and e.markerId == effectData.detectActorEnchantment.markerId and
                object.type.inventory then

            local items = {}
            local inventory = object.type.inventory(object)
            for tp, priority in pairs(enchantmentTypes) do
                for _, item in pairs(inventory:getAll(tp)) do
                    local record = item.type.record(item.recordId)
                    if record and record.enchant and record.name then
                        items[record.name] = {priority, record.name}
                    end
                end
            end

            items = tableLib.values(items, function (a, b)
                return a[1] > b[1]
            end)

            local screenSize = ui.layers[1].size
            local tooltipWidth = screenSize.x / 5

            local itemNames = {}
            for _, itemDt in ipairs(items) do
                table.insert(itemNames, itemDt[2])
            end
            local t = stringLib.getValueEnumString(itemNames, config.data.spDetection.enchantment.maxTooltipItems, l10n("EnchantmentDetectedTooltip"))

            e.content:add{
                type = ui.TYPE.TextEdit,
                props = {
                    text = t,
                    textColor = advWMap.getConfig().ui.defaultColor, ---@diagnostic disable-line: undefined-field
                    textSize = advWMap.getConfig().ui.fontSize, ---@diagnostic disable-line: undefined-field
                    anchor = util.vector2(0.5, 0.5),
                    size = util.vector2(tooltipWidth, 0),
                    multiline = true,
                    wordWrap = true,
                    textAlignH = ui.ALIGNMENT.Center,
                    textAlignV = ui.ALIGNMENT.Center,
                    readOnly = true,
                    autoSize = true,
                }
            }
        end

        if effectData.detectActorKey.markerId and e.markerId == effectData.detectActorKey.markerId and
                object.type.inventory then

            local items = {}
            local inventory = object.type.inventory(object)
            for _, item in pairs(inventory:getAll(types.Miscellaneous)) do
                if item.recordId:find("^key_") then
                    local record = item.type.record(item.recordId)
                    if record and record.name and record.name ~= "" then
                        items[record.name] = true
                    end
                end
            end

            if not next(items) then return end

            items = tableLib.keys(items)

            local screenSize = ui.layers[1].size
            local tooltipWidth = screenSize.x / 5

            local t = stringLib.getValueEnumString(items, config.data.spDetection.enchantment.maxTooltipItems, l10n("KeyDetectedTooltip"))

            e.content:add{
                type = ui.TYPE.TextEdit,
                props = {
                    text = t,
                    textColor = advWMap.getConfig().ui.defaultColor, ---@diagnostic disable-line: undefined-field
                    textSize = advWMap.getConfig().ui.fontSize, ---@diagnostic disable-line: undefined-field
                    anchor = util.vector2(0.5, 0.5),
                    size = util.vector2(tooltipWidth, 0),
                    multiline = true,
                    wordWrap = true,
                    textAlignH = ui.ALIGNMENT.Center,
                    textAlignV = ui.ALIGNMENT.Center,
                    readOnly = true,
                    autoSize = true,
                }
            }
        end
    end)

    async:newUnsavableSimulationTimer(0.25, func)
end

async:newUnsavableSimulationTimer(0.1, init)


return {}