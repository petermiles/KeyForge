-- Tests for KeyForge's macro builder. Run from the repo root with Lua 5.1:  lua tests/test_macro.lua
-- (WoW's API is stubbed out; only the pure macro-building code is exercised.)

local SPELLS = {
  [139] = { "Renew", "Heals the target of 152 damage over 15 sec.", true },
  [17] = { "Power Word: Shield", "Draws on the soul of the party member to shield them, absorbing 44 damage.", true },
  [2061] = { "Flash Heal", "Heals a friendly target for 193 to 237.", true },
  [585] = { "Smite", "Smite an enemy for 15 to 20 Holy damage.", false },
  [589] = { "Shadow Word: Pain", "A word of darkness that causes 30 Shadow damage over 18 sec.", false },
  [527] = { "Dispel Magic", "Dispels magic on the target.", true },
  [10060] = { "Power Infusion", "Infuses the target with power, increasing their spell damage and healing by 20%.", true },
  [15473] = { "Shadowform", "Assume a Shadowform. You may not cast healing spells while in this form.", true },
  [1953] = { "Blink", "Teleports the caster 20 yards forward.", true },
}
local byName = {}
for id, s in pairs(SPELLS) do byName[s[1]] = id end

-- minimal WoW stubs
C_Spell = {
  GetSpellName = function(id) return SPELLS[id] and SPELLS[id][1] end,
  GetSpellDescription = function(id) return SPELLS[id] and SPELLS[id][2] end,
  GetSpellInfo = function(x) local id = type(x) == "number" and x or byName[x]; return id and SPELLS[id] and { spellID = id } end,
  IsSpellHelpful = function(id) return SPELLS[id] and SPELLS[id][3] end,
  SpellHasRange = function(id) return id ~= 15473 and id ~= 1953 end,
}
CLASS = "PRIEST"
UnitClass = function() return "Priest", CLASS end
IsMacClient = function() return true end
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
SlashCmdList = {}
DEFAULT_CHAT_FRAME = { AddMessage = function() end }

local KF = {}
assert(loadfile("Core.lua"))("KeyForge", KF)

local failures, count = 0, 0
local function eq(name, got, want)
  count = count + 1
  if got ~= want then
    failures = failures + 1
    print("FAIL " .. name .. "\n  got:  " .. tostring(got) .. "\n  want: " .. tostring(want))
  end
end
local function spell(id, extra)
  local e = KF.NewEntry("spell", id)
  for k, v in pairs(extra or {}) do e[k] = v end
  return e
end

-- 1. heal on plain, shield on shift: smart targeting, Shadowform dropped for the heal only
eq("priest heal row", KF.BuildMacro({ plain = spell(139), shift = spell(17) }),
  "#showtooltip\n/cancelaura [nomod][mod:ctrl][mod:alt] Shadowform\n"
  .. "/cast [mod:shift,@mouseover,help,nodead][mod:shift] Power Word: Shield; [@mouseover,help,nodead][] Renew")

-- 2. harmful spells: no brackets for the plain one
eq("damage row", KF.BuildMacro({ plain = spell(585), shift = spell(589) }),
  "#showtooltip\n/cast [mod:shift] Shadow Word: Pain; Smite")

-- 3. heal on a modifier only
eq("heal on ctrl", KF.BuildMacro({ plain = spell(589), ctrl = spell(2061) }),
  "#showtooltip\n/cancelaura [mod:ctrl] Shadowform\n/cast [mod:ctrl,@mouseover,help,nodead][mod:ctrl] Flash Heal; Shadow Word: Pain")

-- 4. "heals" only in passing (Power Infusion) is not a heal; dispels aren't heals
eq("power infusion not a heal", KF.IsHeal(10060), false)
eq("dispel not a heal", KF.IsHeal(527), false)
eq("renew is a heal", KF.IsHeal(139), true)

-- 5. other classes get no Shadowform rule
CLASS = "MAGE"
eq("mage heal entry has no leave", spell(139).leave, nil)
CLASS = "PRIEST"

-- 6. target overrides and items
eq("self + cursor + item", KF.BuildMacro({
  plain = spell(585, { target = "cursor" }),
  shift = spell(1953, { target = "self" }),
  alt = { kind = "item", id = 6948 },
}), "#showtooltip\n/cast [mod:shift,@player] Blink; [mod:alt] item:6948; [@cursor] Smite")

-- 7. leave form
eq("leave form", KF.BuildMacro({ plain = spell(2061, { leave = "form", aura = nil }) }),
  "#showtooltip\n/cancelform\n/cast [@mouseover,help,nodead][] Flash Heal")

-- 8. empty row
eq("empty row", KF.BuildMacro({}), nil)

-- 9. long rows drop mouseover to fit 255 letters
local long = { plain = spell(139), shift = spell(17), ctrl = spell(2061), alt = spell(527) }
local full = KF.BuildMacro(long, false)
local body, tooLong = KF.MacroText(long)
eq("long row fits", tooLong, false)
eq("long row shortened only if needed", #full > 255 and (body ~= full) or (body == full), true)

-- 10. second bar: the switch spell flips pages, heals on the second bar flip back
local ctx1 = { switch = "Shadowform", layout = 1, page = 2 }
local ctx2 = { switch = "Shadowform", layout = 2, page = 2 }
eq("switch on normal bar", KF.BuildMacro({ plain = spell(589), shift = spell(15473) }, false, ctx1),
  "#showtooltip\n/cast [mod:shift] Shadowform; Shadow Word: Pain\n/changeactionbar [mod:shift] 2")
eq("switch on second bar", KF.BuildMacro({ plain = spell(589), shift = spell(15473) }, false, ctx2),
  "#showtooltip\n/changeactionbar [mod:shift] 1\n/cast [mod:shift] Shadowform; Shadow Word: Pain")
eq("heal on second bar flips back", KF.BuildMacro({ plain = spell(2061) }, false, ctx2),
  "#showtooltip\n/cancelaura Shadowform\n"
  .. "/changeactionbar 1\n/cast [@mouseover,help,nodead][] Flash Heal")
eq("heal on a normal-bar key flips back too (harmless on page 1)", KF.BuildMacro({ plain = spell(2061) }, false, ctx1),
  "#showtooltip\n/cancelaura Shadowform\n"
  .. "/changeactionbar 1\n/cast [@mouseover,help,nodead][] Flash Heal")
eq("blank cell casts nothing", KF.BuildMacro({ plain = spell(589), shift = { kind = "none" } }),
  "#showtooltip\n/cast Shadow Word: Pain")

-- 11. key names
eq("mouse4", KF.NormalizeKey("mouse4"), "BUTTON4")
eq("lowercase", KF.NormalizeKey(" q "), "Q")
eq("no modifiers", KF.NormalizeKey("SHIFT-1"), nil)

print(("%d/%d passed"):format(count - failures, count))
if failures > 0 then os.exit(1) end
