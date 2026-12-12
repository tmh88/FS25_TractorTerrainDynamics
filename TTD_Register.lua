TractorTerrainDynamicsRegister = {}
TractorTerrainDynamicsRegister.MOD_NAME = "TractorTerrainDynamicsRegister"

local TTD_SPECIALIZATION_ADDED = false

function installTTDSpec()
    if g_specializationManager:getSpecializationByName("tractorTerrainDynamics") == nil then
        
        local addedCount = 0
        local skippedCount = 0
        local errorCount = 0
        
        for typeName, typeDef in pairs(g_vehicleTypeManager.types) do
            if typeDef ~= nil then
                typeDef.specializations = typeDef.specializations or {}
                typeDef.specializationNames = typeDef.specializationNames or {}
                typeDef.specializationsByName = typeDef.specializationsByName or {}
                
                local typeNameLower = typeName:lower()
                
                local hasWheels = false
                local hasDrivable = false
                local hasMotorized = false
                local hasImplement = false
                local hasAttachable = false
                
                for _, specName in ipairs(typeDef.specializationNames) do
                    if specName == "wheels" then hasWheels = true end
                    if specName == "drivable" then hasDrivable = true end
                    if specName == "motorized" then hasMotorized = true end
                    if specName == "implement" then hasImplement = true end
                    if specName == "attachable" then hasAttachable = true end
                end
                
                local shouldAdd = hasWheels and (hasDrivable or hasMotorized or hasImplement or hasAttachable)
                
                if typeNameLower == "generic" then
                    shouldAdd = true
                end
                
                local commonTypes = {"tractor", "combine", "trailer", "car", "harvester"}
                for _, commonType in ipairs(commonTypes) do
                    if string.find(typeNameLower, commonType) then
                        shouldAdd = true
                        break
                    end
                end
                
                if string.find(typeNameLower, "locomotive") or
                   string.find(typeNameLower, "train") or
                   string.find(typeNameLower, "player") or
                   string.find(typeNameLower, "character") or
                   string.find(typeNameLower, "pedestrian") or
                   string.find(typeNameLower, "walker") or
                   string.find(typeNameLower, "people") or
                   string.find(typeNameLower, "traffic") or
                   string.find(typeNameLower, "trainTimberTrailer") or
                   string.find(typeNameLower, "trainTrailer") or
                   string.find(typeNameLower, "animal") or
                   string.find(typeNameLower, "sugarbeet") or
                   string.find(typeNameLower, "woodchips") or
                   string.find(typeNameLower, "grain") or
                   string.find(typeNameLower, "vehicles") then
                    shouldAdd = false
                end
                
                if typeDef.specializationsByName then
                    if typeDef.specializationsByName["woodHarvester"] or
                       typeDef.specializationsByName["crane"] or
                       typeDef.specializationsByName["locomotive"] or
                       typeDef.specializationsByName["player"] then
                        shouldAdd = false
                    end
                end
                
                if shouldAdd then
                    if typeDef.specializationsByName["tractorTerrainDynamics"] == nil then
                        table.insert(typeDef.specializations, TractorTerrainDynamics)
                        table.insert(typeDef.specializationNames, "tractorTerrainDynamics")
                        typeDef.specializationsByName["tractorTerrainDynamics"] = TractorTerrainDynamics
                        
                        table.insert(typeDef.specializations, TractorTerrainDynamicsMP)
                        table.insert(typeDef.specializationNames, "tractorTerrainDynamicsMP")
                        typeDef.specializationsByName["tractorTerrainDynamicsMP"] = TractorTerrainDynamicsMP
                        
                        addedCount = addedCount + 1
                    end
                else
                    skippedCount = skippedCount + 1
                end
            end
        end  
    end
end

function TractorTerrainDynamicsRegister:loadMap(name)    
    local Shared = g_TTD_Shared
    local dedicated = Shared and Shared.isDedicatedServer and Shared.isDedicatedServer()
    if not dedicated and TractorTerrainDynamicsHUD and TractorTerrainDynamicsHUD.loadSavedPosition then
        TractorTerrainDynamicsHUD.loadSavedPosition()
    end
    
    print("[TTD] system loaded successfully")
end

TypeManager.validateTypes = Utils.appendedFunction(TypeManager.validateTypes, function()
    if TTD_SPECIALIZATION_ADDED then
        return
    end
    
    installTTDSpec()
    TTD_SPECIALIZATION_ADDED = true
end)

addModEventListener(TractorTerrainDynamicsRegister)

print("[TTDR]Registration completed")