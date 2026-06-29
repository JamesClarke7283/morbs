-- utils.lua
-- Recursive serialization function
function morbs.recursive_serialize(value, seen)
    if type(value) == "table" then
        if seen[value] then
            return "\"[Circular]\""  -- Handle circular references
        end
        seen[value] = true

        local result = {}
        for k, v in pairs(value) do
            table.insert(result, "[" .. morbs.recursive_serialize(k, seen) .. "]=" .. morbs.recursive_serialize(v, seen))
        end
        return "{" .. table.concat(result, ", ") .. "}"
    elseif type(value) == "string" then
        return minetest.formspec_escape(value)  -- Escape strings for Minetest
    else
        return tostring(value)
    end
end

-- Helper function to clean mob staticdata
local function clean_staticdata(self)
    local tmp = {}
    for key, value in pairs(self) do
        if type(value) ~= "function" and type(value) ~= "nil" and type(value) ~= "userdata" and key ~= "_cmi_components" then
            if key == "object" and value and type(value.get_properties) == "function" then
                -- Retrieve properties from the object if it's an entity object
                tmp[key] = value:get_properties()
            else
                -- Copy the value as is for other keys
                tmp[key] = value
            end
        end
    end
    return tmp
end


-- Function to serialize the entity's data with improved handling and logging
-- Function to serialize the entity's data with improved handling and logging
-- Function to serialize the entity's data with improved handling and logging
-- Function to serialize the entity's data with improved handling and logging
-- Function to serialize the entity's data with improved handling and logging
function morbs.serialize_entity(entity)
    local entity_data = entity:get_luaentity()

    if not entity_data then
        minetest.log("error", "[Morbs] Error in serializing entity: entity data is nil")
        return nil
    end

    -- Log the raw entity data
    minetest.log("action", "[Morbs] Raw Entity Data: " .. dump(entity_data))

    -- Clean the entity data before serialization
    local cleaned_data = clean_staticdata(entity_data)

    -- Log the cleaned entity data
    minetest.log("action", "[Morbs] Cleaned Entity Data: " .. dump(cleaned_data))

    -- Find and add the 'textures' field from various possible locations
    cleaned_data.textures = cleaned_data.textures or entity_data.textures or entity_data.base_texture or
                             (entity_data.visual and entity_data.visual.texture)

    if not cleaned_data.textures then
        minetest.log("error", "[Morbs] Textures missing in entity data for serialization")
        return nil
    end

    -- Ensure the name field is present
    cleaned_data.name = cleaned_data.name or entity_data.name
    if not cleaned_data.name then
        minetest.log("error", "[Morbs] Name field missing in entity data for serialization")
        return nil
    end

    -- Serialize and return the cleaned data
    local serialized_data = minetest.serialize(cleaned_data)
    minetest.log("action", "[Morbs] Serialized Entity Data: " .. serialized_data)
    return serialized_data
end









-- Work out a human-friendly display name for an entity
function morbs.get_entity_display_name(luaentity)
    if not luaentity then
        return nil
    end

    -- Prefer an explicit nametag, then a mob-provided description, then the registered name
    local name = luaentity.nametag
    if not name or name == "" then
        name = luaentity.description
    end
    if not name or name == "" then
        local registered = minetest.registered_entities[luaentity.name]
        if registered then
            name = registered.description
        end
    end
    if not name or name == "" then
        name = luaentity.name
    end
    if not name or name == "" then
        return nil
    end

    -- Strip a "mod:" prefix and prettify (e.g. "mobs_animal:sheep" -> "Sheep")
    name = name:gsub("^[%w_]+:", "")
    name = name:gsub("_", " ")
    name = name:gsub("(%a)([%w]*)", function(first, rest)
        return first:upper() .. rest
    end)

    return name
end

-- Function to capture an entity
function morbs.capture_entity(user, object)
    if not object or not user then
        return nil  -- No changes made to the wielded item if error conditions are met
    end

    local itemstack = user:get_wielded_item()

    -- Check if the wielded item is an empty Morb
    if itemstack:get_name() ~= "morbs:morb_empty" then
        return nil  -- No changes made if not wielding an empty Morb
    end

    -- Serialize the entity's data
    local serialized_data = morbs.serialize_entity(object)

    -- Work out a friendly display name for the captured mob
    local mob_name = morbs.get_entity_display_name(object:get_luaentity())

    -- Create a new ItemStack for the occupied Morb
    local new_stack = ItemStack("morbs:morb_occupied")
    local new_meta = new_stack:get_meta()
    new_meta:set_string("entity", serialized_data)

    -- Store the name and show it in the item's tooltip/description
    if mob_name and mob_name ~= "" then
        new_meta:set_string("mob_name", mob_name)
        new_meta:set_string("description", mob_name .. " Morb")
    end

    -- Remove the captured entity
    object:remove()

    -- Replace the empty Morb with the occupied one
    if itemstack:get_count() > 1 then
        itemstack:take_item()  -- Decrease the stack of empty Morbs by one
        if user:get_inventory():room_for_item("main", new_stack) then
            user:get_inventory():add_item("main", new_stack)
        else
            minetest.add_item(user:get_pos(), new_stack)  -- Drop the occupied Morb if inventory is full
        end
    else
        itemstack:replace(new_stack)  -- Replace the stack with a single occupied Morb
    end

    return itemstack  -- Return the modified wielded item
end


-- Function to release an entity
function morbs.release_entity(pos, itemstack, user)
    local meta = itemstack:get_meta()
    local serialized_data = meta:get_string("entity")

    minetest.log("action", "[Morbs] Serialized Data: " .. serialized_data)

    if serialized_data and serialized_data ~= "" then
        local entity_properties = minetest.deserialize(serialized_data)

        if entity_properties and entity_properties.name then
            minetest.chat_send_player(user:get_player_name(), "Deserialized data: " .. dump(entity_properties))

            -- Corrected part: Pass only the name and serialized_data (as string) to add_entity
            local spawned_entity = minetest.add_entity(pos, entity_properties.name, serialized_data)
            if spawned_entity then
                minetest.chat_send_player(user:get_player_name(), "Entity released successfully.")
                return ItemStack("morbs:morb_empty")
            else
                minetest.chat_send_player(user:get_player_name(), "Failed to spawn entity.")
            end
        else
            minetest.chat_send_player(user:get_player_name(), "Invalid or missing entity data.")
        end
    else
        minetest.chat_send_player(user:get_player_name(), "No serialized data found.")
    end

    return ItemStack("morbs:morb_occupied") -- Return the original item if release fails
end
