--[[ Generated with https://github.com/TypeScriptToLua/TypeScriptToLua ]]
local ____exports = {}
local CampRead = require(GetScriptDirectory().."/FunLib/humaniser/camp_read")
local Claims = require(GetScriptDirectory().."/FunLib/humaniser/claims")
local CreepClaim = require(GetScriptDirectory().."/FunLib/humaniser/creep_claim")
local FogMemory = require(GetScriptDirectory().."/FunLib/humaniser/fog_memory")
____exports.READS = {camp = CampRead, creep = CreepClaim, claims = Claims, fog = FogMemory}
return ____exports
