--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local Claims = require(GetScriptDirectory().."/FunLib/humaniser/claims")
local CreepClaim = require(GetScriptDirectory().."/FunLib/humaniser/creep_claim")
local TowerRead = require(GetScriptDirectory().."/FunLib/humaniser/tower_read")
____exports.READS = {camp = CampRead, creep = CreepClaim, claims = Claims, tower = TowerRead}
return ____exports
