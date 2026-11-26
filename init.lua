--[[
Stats Mod
Copyright (C) 2013 PilzAdam <pilzadam@minetest.net>

This program is free software: you can redistribute it and/or modify
it under the terms of the GNU General Public License as published by
the Free Software Foundation, either version 3 of the License, or
(at your option) any later version.

This program is distributed in the hope that it will be useful,
but WITHOUT ANY WARRANTY; without even the implied warranty of
MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
GNU General Public License for more details.

You should have received a copy of the GNU General Public License
along with this program.  If not, see <http://www.gnu.org/licenses/>.
]]

--
-- API
--

stats = {}
local playerstats = {}
local world_path = minetest.get_worldpath()
local json_file = world_path .. "/stats.json"

stats.registered_stats = {}
function stats.register_stat(def)
	table.insert(stats.registered_stats, def)
end

function stats.set_stat(player, name, value)
	local pname = type(player) == "string" and player or player:get_player_name()
	if not playerstats[pname] then
		playerstats[pname] = {}
	end
	playerstats[pname][name] = value
end

function stats.increase_stat(player, name, value)
	local pname = type(player) == "string" and player or player:get_player_name()
	if not playerstats[pname] then
		playerstats[pname] = {}
	end
	if not playerstats[pname][name] then
		playerstats[pname][name] = 0
	end
	playerstats[pname][name] = playerstats[pname][name] + value
end

function stats.get_stat(player, name)
	local pname = type(player) == "string" and player or player:get_player_name()
	if not playerstats[pname] then return 0 end
	return playerstats[pname][name] or 0
end

--
-- End API
--

stats.register_stat({
	name = "digged_nodes",
	description = function(value)
		return " - Digged nodes: "..value
	end,
})

stats.register_stat({
	name = "placed_nodes",
	description = function(value)
		return " - Placed nodes: "..value
	end,
})

stats.register_stat({
	name = "died",
	description = function(value)
		return " - Died: "..value
	end,
})

stats.register_stat({
	name = "played_time",
	description = function(time)
		time = math.floor(time)
		local timestring = "" .. (time%60) .. "s"
		time = math.floor(time/60)
		if time > 0 then
			timestring = (time%60) .. "m " .. timestring
		end
		time = math.floor(time/60)
		if time > 0 then
			timestring = (time%24) .. "h " .. timestring
		end
		time = math.floor(time/24)
		if time > 0 then
			timestring = time .. "d " .. timestring
		end
		return " - Time played: "..timestring
	end,
})

stats.register_stat({
	name = "crafted",
	description = function(value) return " - Crafted items: " .. value end,
})

-- Load stats
local function load_stats()
	local file = io.open(json_file, "r")
	if file then
		-- Load modern JSON
		local content = file:read("*all")
		file:close()
		local table_data = minetest.parse_json(content)
		if type(table_data) == "table" then
			playerstats = table_data
		else
			minetest.log("error", "[Stats] Corrupted stats.json file")
		end
	else
		-- Migration: Load old stats.txt if JSON doesn't exist
		local old_file = io.open(world_path .. "/stats.txt", "r")
		if old_file then
			local content = old_file:read("*all")
			old_file:close()
			local table_data = minetest.deserialize(content)
			if type(table_data) == "table" then
				playerstats = table_data
				minetest.log("action", "[Stats] Successfully migrated old stats.txt to new JSON format.")
			end
		end
	end
end

local function save_stats()
	-- an empty table would be written as "null", which load_stats reports as corrupted
	local json_data = next(playerstats) == nil and "{}" or minetest.write_json(playerstats)
	if json_data then
		minetest.safe_file_write(json_file, json_data)
	else
		minetest.log("error", "[Stats] Can't serialize stats to JSON")
	end
end

-- Removes all stats of a player (e.g. when the account is deleted) and saves immediately,
-- so the name disappears from stats.json right away.
function stats.remove_player(player)
	local pname = type(player) == "string" and player or player:get_player_name()
	if playerstats[pname] == nil then return false end
	playerstats[pname] = nil
	save_stats()
	return true
end

load_stats()

local play_timer = 0
local save_timer = 0
minetest.register_globalstep(function(dtime)
	play_timer = play_timer + dtime
	save_timer = save_timer + dtime
	
	if play_timer >= 1.0 then
		for _, player in ipairs(minetest.get_connected_players()) do
			stats.increase_stat(player, "played_time", play_timer)
		end
		play_timer = 0
	end
	
	if save_timer >= 30 then
		save_timer = 0
		save_stats()
	end
end)

minetest.register_on_shutdown(function() 
	save_stats()
end)

minetest.register_on_dignode(function(pos, oldnode, player)
	if player and player:is_player() then
		stats.increase_stat(player, "digged_nodes", 1)
	end
end)

minetest.register_on_placenode(function(pos, newnode, player, oldnode, itemstack)
	if player and player:is_player() then
		stats.increase_stat(player, "placed_nodes", 1)
	end
end)

minetest.register_on_dieplayer(function(player)
	stats.increase_stat(player, "died", 1)
end)

minetest.register_on_craft(function(itemstack, player, old_craft_grid, craft_inv)
	if player and player:is_player() then
		stats.increase_stat(player, "crafted", itemstack:get_count())
	end
end)

minetest.register_chatcommand("stats", {
	params = "[name]",
	description = "Prints the stats of the player",
	privs = {},
	func = function(name, param)
		local target_name = param
		if target_name == "" then
			target_name = name
		end
		
		if not playerstats[target_name] then
			return false, "No stats found for " .. target_name
		end
		
		local output = {"Stats for " .. target_name .. ":"}
		for _, def in ipairs(stats.registered_stats) do
			local value = stats.get_stat(target_name, def.name)
			table.insert(output, def.description(value))
		end
		
		return true, table.concat(output, "\n")
	end,
})