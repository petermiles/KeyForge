-- KeyForge core: layout data, macro building, keybindings, events and the public API.
local ADDON, KF = ...
KF = KF or {}
_G.KeyForge = KF

---------------------------------------------------------------------------------------------
-- Constants
---------------------------------------------------------------------------------------------
KF.MODS = {
  { id = "plain", label = "Plain" },
  { id = "shift", label = "Shift", cond = "mod:shift", bind = "SHIFT-" },
  { id = "ctrl",  label = "Ctrl",  cond = "mod:ctrl",  bind = "CTRL-" },
  { id = "alt",   label = (IsMacClient and IsMacClient()) and "Option" or "Alt", cond = "mod:alt", bind = "ALT-" },
}
KF.DEFAULT_KEYS = { "1", "2", "3", "4", "5", "6", "Q", "E", "R", "F", "Z", "X", "C", "V", "G", "T" }
KF.MAX_KEYS = 24
KF.MACRO_LIMIT = 255

-- Who a spell lands on. "auto" = smart for helpful spells, normal for the rest.
KF.TARGETS = {
  { id = "auto",      label = "Automatic" },
  { id = "smart",     label = "Mouseover, else friendly target, else you" },
  { id = "mouseover", label = "Mouseover, else target" },
  { id = "self",      label = "Always yourself" },
  { id = "cursor",    label = "At the cursor (ground spells)" },
  { id = "none",      label = "Normal (your target)" },
}
-- What to drop before casting (a spell blocked by a form or buff).
KF.LEAVES = {
  { id = nil,    label = "Nothing" },
  { id = "form", label = "Leave shapeshift form" },
  { id = "aura", label = "Cancel a buff..." },
}

---------------------------------------------------------------------------------------------
-- Game API helpers (overridable in tests)
---------------------------------------------------------------------------------------------
function KF.SpellName(id)
  if not id then return nil end
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
  return GetSpellInfo and (GetSpellInfo(id)) or nil
end
function KF.SpellIcon(id)
  if not id then return nil end
  if C_Spell and C_Spell.GetSpellTexture then return C_Spell.GetSpellTexture(id) end
  return GetSpellTexture and GetSpellTexture(id) or nil
end
function KF.ItemIcon(id)
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
  return GetItemIcon and GetItemIcon(id) or nil
end
function KF.SpellDescription(id)
  if C_Spell and C_Spell.GetSpellDescription then
    local ok, d = pcall(C_Spell.GetSpellDescription, id)
    if ok then return d end
  end
  return GetSpellDescription and GetSpellDescription(id) or nil
end
function KF.Knows(spell)
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, spell)
    return ok and info ~= nil
  end
  return GetSpellInfo and GetSpellInfo(spell) ~= nil
end
function KF.IsHelpful(id)
  if C_Spell and C_Spell.IsSpellHelpful then
    local ok, v = pcall(C_Spell.IsSpellHelpful, id)
    if ok and v ~= nil then return v and true or false end
  end
  local name = KF.SpellName(id)
  if name and IsHelpfulSpell then
    local ok, v = pcall(IsHelpfulSpell, name)
    if ok then return v and true or false end
  end
  return false
end
-- A healing spell, judged by its description ("Heals the target ...", "restores 500 health").
function KF.IsHeal(id)
  local d = KF.SpellDescription(id)
  if type(d) ~= "string" or d == "" then return false end
  d = d:lower()
  return d:find("%f[%a]heals?%f[%A]") ~= nil or d:find("restores? %d+ health") ~= nil
end

local function print_(msg) DEFAULT_CHAT_FRAME:AddMessage("|cffff9a1fKeyForge|r: " .. tostring(msg)) end
KF.Print = print_

---------------------------------------------------------------------------------------------
-- Class presets: applied when you drop a spell on a key (change them from the right-click menu).
---------------------------------------------------------------------------------------------
KF.PRESETS = {
  -- WoW Forever's Shadowform: "you may not cast healing spells while in this form."
  PRIEST = function(e)
    if e.kind ~= "spell" or not KF.IsHeal(e.id) then return end
    local sf = KF.SpellName(15473)
    if sf and KF.Knows(sf) then e.leave, e.aura = "aura", sf end
  end,
}

function KF.NewEntry(kind, id)
  local e = { kind = kind, id = id }
  if kind == "spell" then
    e.name = KF.SpellName(id)
    e.help = KF.IsHelpful(id)
  end
  e.target = "auto"
  local class = UnitClass and select(2, UnitClass("player"))
  local preset = class and KF.PRESETS[class]
  if preset then pcall(preset, e) end
  return e
end

---------------------------------------------------------------------------------------------
-- Macro building (pure: takes a row of cells, returns the macro text)
---------------------------------------------------------------------------------------------
local function targetConds(e, simple)
  local t = e.target or "auto"
  if t == "auto" then t = e.help and "smart" or "none" end
  if simple and (t == "smart" or t == "mouseover") then t = "none" end
  if t == "smart" then return { "@mouseover,help,nodead", "" } end
  if t == "mouseover" then return { "@mouseover,exists,nodead", "" } end
  if t == "self" then return { "@player" } end
  if t == "cursor" then return { "@cursor" } end
  return { "" }
end

local function castText(e)
  if e.kind == "item" then return "item:" .. e.id end
  return KF.SpellName(e.id) or e.name
end

local function clause(cond, e, simple)
  local out = {}
  for _, t in ipairs(targetConds(e, simple)) do
    local parts = {}
    if cond then parts[#parts + 1] = cond end
    if t ~= "" then parts[#parts + 1] = t end
    out[#out + 1] = "[" .. table.concat(parts, ",") .. "]"
  end
  local s = table.concat(out)
  if s == "[]" then s = "" end -- a lone plain spell needs no brackets
  return s
end

-- row = { plain = entry, shift = entry, ctrl = entry, alt = entry }
function KF.BuildMacro(row, simple)
  if not row then return nil end
  local casts, leaves, leaveOrder = {}, {}, {}
  local function addLeave(e, conds)
    if not e.leave then return end
    local k = e.leave == "form" and "form" or ("aura:" .. (e.aura or ""))
    if e.leave == "aura" and (not e.aura or e.aura == "") then return end
    if not leaves[k] then leaves[k] = {}; leaveOrder[#leaveOrder + 1] = k end
    for _, c in ipairs(conds) do leaves[k][#leaves[k] + 1] = "[" .. c .. "]" end
  end
  local empty = {}
  for i = 2, #KF.MODS do
    local m = KF.MODS[i]
    local e = row[m.id]
    local name = e and castText(e)
    if name then
      local c = clause(m.cond, e, simple)
      casts[#casts + 1] = (c ~= "" and (c .. " ") or "") .. name
      addLeave(e, { m.cond })
    else
      empty[#empty + 1] = m.cond
    end
  end
  local e = row.plain
  local name = e and castText(e)
  if name then
    local c = clause(nil, e, simple)
    casts[#casts + 1] = (c ~= "" and (c .. " ") or "") .. name
    -- the plain spell also fires with a modifier whose column is empty
    local conds = { "nomod" }
    for _, c2 in ipairs(empty) do conds[#conds + 1] = c2 end
    addLeave(e, conds)
  end
  if #casts == 0 then return nil end
  local lines = { "#showtooltip" }
  for _, k in ipairs(leaveOrder) do
    if k == "form" then
      lines[#lines + 1] = "/cancelform " .. table.concat(leaves[k])
    else
      lines[#lines + 1] = "/cancelaura " .. table.concat(leaves[k]) .. " " .. k:sub(6)
    end
  end
  lines[#lines + 1] = "/cast " .. table.concat(casts, "; ")
  return table.concat(lines, "\n")
end

-- The macro text, shortened (mouseover dropped) if it's over WoW's 255-letter limit.
function KF.MacroText(row)
  local body = KF.BuildMacro(row, false)
  if body and #body > KF.MACRO_LIMIT then body = KF.BuildMacro(row, true) end
  local tooLong = body and #body > KF.MACRO_LIMIT
  return body, tooLong
end

---------------------------------------------------------------------------------------------
-- Saved data: KeyForgeDB (per character)
--   keys = { "1", "2", ... }   cells[key][mod] = entry   opts = { lockPage = bool }
--   snapshot.keys[combo] = what that key did before KeyForge unbound it
---------------------------------------------------------------------------------------------
local DB
function KF.DB() return DB end

local function initDB()
  KeyForgeDB = KeyForgeDB or {}
  DB = KeyForgeDB
  DB.keys = DB.keys or { unpack(KF.DEFAULT_KEYS) }
  DB.cells = DB.cells or {}
  DB.opts = DB.opts or {}
  DB.snapshot = DB.snapshot or { keys = {} }
  DB.snapshot.keys = DB.snapshot.keys or {}
end

function KF.Cell(key, mod) return DB.cells[key] and DB.cells[key][mod] end
function KF.SetCell(key, mod, e)
  DB.cells[key] = DB.cells[key] or {}
  DB.cells[key][mod] = e
  if not next(DB.cells[key]) then DB.cells[key] = nil end
end
function KF.RowHasAny(key) return DB.cells[key] ~= nil and next(DB.cells[key]) ~= nil end
function KF.MacroName(key) return "KF " .. key end

function KF.NormalizeKey(s)
  s = (s or ""):upper():gsub("%s", "")
  s = s:gsub("^MOUSE(%d)$", "BUTTON%1")
  if s == "" or s:find("^SHIFT%-") or s:find("^CTRL%-") or s:find("^ALT%-") or s:find("^META%-") then return nil end
  if #s > 12 then return nil end
  return s
end
function KF.AddKey(key)
  key = KF.NormalizeKey(key)
  if not key then return false, "That isn't a key name (try 4, H, F1, BUTTON4)." end
  for _, k in ipairs(DB.keys) do if k == key then return false, key .. " is already in the list." end end
  if #DB.keys >= KF.MAX_KEYS then return false, "That's the most keys KeyForge shows (" .. KF.MAX_KEYS .. ")." end
  DB.keys[#DB.keys + 1] = key
  return true
end
function KF.RemoveKey(key)
  for i, k in ipairs(DB.keys) do
    if k == key then table.remove(DB.keys, i); break end
  end
  DB.cells[key] = nil
end

---------------------------------------------------------------------------------------------
-- Writing macros and freeing modifier keys
---------------------------------------------------------------------------------------------
local function saveBindings() SaveBindings(GetCurrentBindingSet and GetCurrentBindingSet() or 1) end
local function keepKey(combo)
  if DB.snapshot.keys[combo] == nil then DB.snapshot.keys[combo] = GetBindingAction(combo) or "" end
end

local function writeMacro(key)
  local name = KF.MacroName(key)
  local body, tooLong = KF.MacroText(DB.cells[key])
  if tooLong then
    print_("|cffff4040The " .. key .. " row is too long for one macro|r (" .. KF.MACRO_LIMIT .. " letters). Remove a spell from it.")
    body = body:sub(1, KF.MACRO_LIMIT)
  end
  local idx = GetMacroIndexByName(name)
  if not body then
    -- keep the (now empty) macro so it doesn't vanish from your bars
    if idx and idx > 0 then EditMacro(idx, name, "INV_MISC_QUESTIONMARK", "#showtooltip\n") end
    return idx
  end
  if idx and idx > 0 then
    EditMacro(idx, name, "INV_MISC_QUESTIONMARK", body)
    return idx
  end
  local ok, newIdx = pcall(CreateMacro, name, "INV_MISC_QUESTIONMARK", body, true)
  if not (ok and newIdx) then ok, newIdx = pcall(CreateMacro, name, "INV_MISC_QUESTIONMARK", body, false) end
  if not (ok and newIdx) then
    print_("|cffff4040Couldn't make the " .. name .. " macro|r: your macro list is full.")
    return nil
  end
  return newIdx
end

-- Shift-1 etc. must be unbound or WoW runs that binding instead of the key's macro.
local function freeModifierKeys()
  local changed = false
  for _, key in ipairs(DB.keys) do
    for i = 2, #KF.MODS do
      local m = KF.MODS[i]
      local combo = m.bind .. key
      if KF.Cell(key, m.id) and (GetBindingAction(combo) or "") ~= "" then
        keepKey(combo)
        SetBinding(combo)
        changed = true
      end
    end
  end
  if changed then saveBindings() end
end

-- The main bar can be kept on page 1: WoW's page keys (Shift + mouse wheel, Shift-1..6 ...) are
-- unbound and the page is put back if it changes.
local PAGE_CMDS = { "NEXTACTIONPAGE", "PREVIOUSACTIONPAGE", "ACTIONPAGE1", "ACTIONPAGE2",
  "ACTIONPAGE3", "ACTIONPAGE4", "ACTIONPAGE5", "ACTIONPAGE6" }
function KF.LockPaging()
  if InCombatLockdown() or not DB.opts.lockPage then return end
  local n = 0
  for _, cmd in ipairs(PAGE_CMDS) do
    for _, key in ipairs({ GetBindingKey(cmd) }) do keepKey(key); SetBinding(key); n = n + 1 end
  end
  if n > 0 then saveBindings(); print_("Main bar kept on page 1 (" .. n .. " page keys unbound).") end
  if GetActionBarPage and GetActionBarPage() ~= 1 and ChangeActionBarPage then ChangeActionBarPage(1) end
end

KF.pending = false
function KF.Rebuild()
  if not DB then return end
  if InCombatLockdown() then
    KF.pending = true
    if KF.RefreshUI then KF.RefreshUI() end
    return
  end
  KF.pending = false
  for _, key in ipairs(DB.keys) do
    if KF.RowHasAny(key) or GetMacroIndexByName(KF.MacroName(key)) > 0 then writeMacro(key) end
  end
  freeModifierKeys()
  if KF.RefreshUI then KF.RefreshUI() end
end

function KF.Restore()
  if InCombatLockdown() then print_("Can't change keybindings in combat."); return end
  for combo, action in pairs(DB.snapshot.keys) do
    if action ~= "" then SetBinding(combo, action) else SetBinding(combo) end
  end
  saveBindings()
  for _, key in ipairs(DB.keys) do
    local idx = GetMacroIndexByName(KF.MacroName(key))
    if idx and idx > 0 then DeleteMacro(idx) end
  end
  DB.snapshot.keys = {}
  DB.opts.lockPage = false
  print_("Keybindings put back and the KF macros deleted. Your layout is kept; /kf brings it back.")
end

---------------------------------------------------------------------------------------------
-- Public API for other addons: KeyForge.Import(cells, keys) fills empty rows.
---------------------------------------------------------------------------------------------
function KF.Import(cells, keys)
  if not DB or InCombatLockdown() then return false end
  for _, k in ipairs(keys or {}) do if not tContains(DB.keys, k) then KF.AddKey(k) end end
  for key, row in pairs(cells or {}) do
    for mod, e in pairs(row) do
      if not KF.Cell(key, mod) then
        local entry = KF.NewEntry(e.kind or "spell", e.id)
        if e.target then entry.target = e.target end
        if e.leave then entry.leave, entry.aura = e.leave, e.aura end
        KF.SetCell(key, mod, entry)
      end
    end
  end
  KF.Rebuild()
  return true
end

---------------------------------------------------------------------------------------------
-- Slash command and events
---------------------------------------------------------------------------------------------
SLASH_KEYFORGE1, SLASH_KEYFORGE2 = "/keyforge", "/kf"
SlashCmdList.KEYFORGE = function(msg)
  msg = (msg or ""):lower():match("^%s*(.-)%s*$")
  if msg == "restore" then KF.Restore()
  elseif msg == "help" then
    print_("|cffffffff/kf|r open the window  |  |cffffffff/kf restore|r put your old keybindings back and delete the KF macros")
  elseif KF.ToggleUI then KF.ToggleUI() end
end

local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:RegisterEvent("SPELLS_CHANGED")
f:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
f:SetScript("OnEvent", function(_, ev, arg1)
  if ev == "ADDON_LOADED" then
    if arg1 == ADDON then initDB() end
  elseif not DB then
    return
  elseif ev == "PLAYER_LOGIN" then
    C_Timer.After(2, function() KF.LockPaging(); KF.Rebuild() end)
  elseif ev == "PLAYER_REGEN_ENABLED" then
    if KF.pending then KF.Rebuild() end
    if DB.opts.lockPage and GetActionBarPage and GetActionBarPage() ~= 1 then ChangeActionBarPage(1) end
  elseif ev == "SPELLS_CHANGED" then
    if KF.RefreshUI then KF.RefreshUI() end
  elseif ev == "ACTIONBAR_PAGE_CHANGED" then
    if DB.opts.lockPage then
      C_Timer.After(0, function()
        if not InCombatLockdown() and GetActionBarPage() ~= 1 then ChangeActionBarPage(1) end
      end)
    end
  end
end)
