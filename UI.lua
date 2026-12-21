-- KeyForge window: one row per key, one column per modifier, drag and drop.
local _, KF = ...

local CELL, GAP, ROWH = 32, 6, 36
local X0, Y0 = 60, -126
local UI
local rows = {}
local current = 1 -- 1 = normal bar, 2 = second bar

local function DBk() return KF.DB() end

local function openSpellbook()
  if PlayerSpellsUtil and PlayerSpellsUtil.ToggleSpellBookFrame then
    pcall(PlayerSpellsUtil.ToggleSpellBookFrame)
  elseif ToggleSpellBook then
    pcall(ToggleSpellBook, BOOKTYPE_SPELL or "spell")
  end
end

-- What's on the cursor, as a KeyForge entry.
local function cursorEntry()
  local t, a, _, c = GetCursorInfo()
  if t == "spell" then
    local id = c
    if not id and C_SpellBook and C_SpellBook.GetSpellBookItemInfo and a then
      local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
      local ok, info = pcall(C_SpellBook.GetSpellBookItemInfo, a, bank)
      id = ok and info and (info.spellID or info.actionID) or nil
    end
    if id then return KF.NewEntry("spell", id) end
  elseif t == "item" and a then
    return KF.NewEntry("item", a)
  elseif t == "macro" then
    KF.Print("Macros can't go inside a key. Drag the spell itself from your spellbook.")
  elseif t then
    KF.Print("Only spells and items can go on a key.")
  end
end

local function notInCombat()
  if InCombatLockdown() then KF.Print("Can't change keys in combat."); return false end
  return true
end

local function dropOn(btn)
  if not notInCombat() then return end
  local e = cursorEntry()
  if not e then return end
  ClearCursor()
  KF.SetCell(btn.key, btn.mod, e, current)
  KF.Rebuild()
end

---------------------------------------------------------------------------------------------
-- Right-click menu: target, what to drop first, clear
---------------------------------------------------------------------------------------------
StaticPopupDialogs["KEYFORGE_AURA"] = {
  text = "Cancel which buff before casting? (for example Shadowform, Stealth, Prowl)",
  button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel",
  hasEditBox = true, timeout = 0, whileDead = true, hideOnEscape = true, preferredIndex = 3,
  OnShow = function(self, data)
    local eb = self.editBox or (self.GetEditBox and self:GetEditBox())
    if eb then eb:SetText(data and data.aura or ""); eb:SetFocus() end
  end,
  OnAccept = function(self, data)
    local eb = self.editBox or (self.GetEditBox and self:GetEditBox())
    local name = eb and eb:GetText() and eb:GetText():match("^%s*(.-)%s*$") or ""
    if data and data.entry and notInCombat() then
      if name == "" then data.entry.leave, data.entry.aura = nil, nil
      else data.entry.leave, data.entry.aura = "aura", name end
      KF.Rebuild()
    end
  end,
  EditBoxOnEnterPressed = function(self)
    local p = self:GetParent()
    local d = StaticPopupDialogs["KEYFORGE_AURA"]
    d.OnAccept(p, p.data)
    p:Hide()
  end,
}

local function cellTitle(btn)
  return (btn.mod == "plain" and "" or (btn.modLabel .. "-")) .. btn.key
end

local function openMenu(btn)
  local e = KF.Cell(btn.key, btn.mod, current)
  if not e and current == 2 and KF.Cell(btn.key, btn.mod, 1) and MenuUtil and MenuUtil.CreateContextMenu then
    MenuUtil.CreateContextMenu(btn, function(_, root)
      root:CreateTitle(cellTitle(btn) .. " (from your normal bar)")
      root:CreateButton("Leave empty on the second bar", function()
        if notInCombat() then KF.SetCell(btn.key, btn.mod, { kind = "none" }, 2); KF.Rebuild() end
      end)
    end)
    return
  end
  if not e then return end
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    if notInCombat() then KF.SetCell(btn.key, btn.mod, nil, current); KF.Rebuild() end
    return
  end
  MenuUtil.CreateContextMenu(btn, function(_, root)
    root:CreateTitle(cellTitle(btn) .. ": " .. (e.kind == "item" and "item" or (KF.SpellName(e.id) or e.name or "?")))
    if e.kind == "none" then
      root:CreateButton("Use the normal bar's spell", function()
        if notInCombat() then KF.SetCell(btn.key, btn.mod, nil, current); KF.Rebuild() end
      end)
      return
    end
    if e.kind == "spell" then
      local tgt = root:CreateButton("Cast on")
      for _, t in ipairs(KF.TARGETS) do
        local label = t.label
        if t.id == "auto" then label = label .. (e.help and " (smart)" or " (normal)") end
        tgt:CreateRadio(label, function() return (e.target or "auto") == t.id end, function()
          if notInCombat() then e.target = t.id; KF.Rebuild() end
        end)
      end
    end
    local lv = root:CreateButton("Before casting")
    for _, l in ipairs(KF.LEAVES) do
      local label = l.label
      if l.id == "aura" and e.leave == "aura" and e.aura then label = "Cancel buff: " .. e.aura end
      lv:CreateRadio(label, function() return e.leave == l.id end, function()
        if not notInCombat() then return end
        if l.id == "aura" then
          StaticPopup_Show("KEYFORGE_AURA", nil, nil, { entry = e, aura = e.aura })
        else
          e.leave, e.aura = l.id, nil
          KF.Rebuild()
        end
      end)
    end
    root:CreateDivider()
    root:CreateButton("Clear", function()
      if notInCombat() then KF.SetCell(btn.key, btn.mod, nil, current); KF.Rebuild() end
    end)
  end)
end

---------------------------------------------------------------------------------------------
-- Cells
---------------------------------------------------------------------------------------------
local function describe(e)
  local t = e.target or "auto"
  if t == "auto" then t = e.help and "smart" or "none" end
  local lines = {}
  for _, x in ipairs(KF.TARGETS) do if x.id == t then lines[#lines + 1] = "Cast on: " .. x.label end end
  if e.leave == "form" then lines[#lines + 1] = "Leaves your shapeshift form first"
  elseif e.leave == "aura" and e.aura then lines[#lines + 1] = "Cancels " .. e.aura .. " first" end
  return lines
end

local function cellOnEnter(btn)
  local e = KF.Cell(btn.key, btn.mod, current)
  local inherited = false
  if not e and current == 2 then e = KF.Cell(btn.key, btn.mod, 1); inherited = e ~= nil end
  GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
  if current == 2 and not KF.OnMainBar(btn.key) then
    GameTooltip:SetText(btn.key .. " isn't a main bar key")
    GameTooltip:AddLine("Only keys bound to main bar buttons switch with the second bar. This key keeps its normal spells.", 1, 1, 1, true)
  elseif e and e.kind == "none" then
    GameTooltip:SetText(cellTitle(btn) .. ": empty on the second bar")
    GameTooltip:AddLine("Right-click to use the normal bar's spell here again.", 1, 1, 1, true)
  elseif inherited then
    if e.kind == "item" then GameTooltip:SetItemByID(e.id) else GameTooltip:SetSpellByID(e.id) end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Same as your normal bar. Drop a spell here to use a different one on the second bar.", 0.6, 0.6, 1, true)
  elseif e then
    if e.kind == "item" then GameTooltip:SetItemByID(e.id) else GameTooltip:SetSpellByID(e.id) end
    GameTooltip:AddLine(" ")
    for _, l in ipairs(describe(e)) do GameTooltip:AddLine(l, 1, 0.82, 0.3, true) end
    GameTooltip:AddLine("Drag to move. Right-click for options.", 0.6, 0.6, 1, true)
  else
    GameTooltip:SetText(cellTitle(btn))
    GameTooltip:AddLine("Drag a spell here from your spellbook, or an item from your bags.", 1, 1, 1, true)
  end
  GameTooltip:Show()
end

local function square(parent, r, g, b, er, eg, eb)
  local btn = CreateFrame("Button", nil, parent, "BackdropTemplate")
  btn:SetSize(CELL, CELL)
  btn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  btn:SetBackdropColor(r, g, b, 1)
  btn:SetBackdropBorderColor(er, eg, eb, 1)
  btn.icon = btn:CreateTexture(nil, "ARTWORK")
  btn.icon:SetPoint("TOPLEFT", 2, -2); btn.icon:SetPoint("BOTTOMRIGHT", -2, 2)
  btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  btn:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
  return btn
end

local function makeCell(parent, m)
  local b = square(parent, 0.08, 0.08, 0.1, 0.3, 0.3, 0.35)
  b.mod, b.modLabel = m.id, m.label
  b.badge = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.badge:SetPoint("BOTTOMRIGHT", -1, 2)
  b:RegisterForDrag("LeftButton")
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnReceiveDrag", dropOn)
  b:SetScript("OnClick", function(self, button)
    if button == "RightButton" then openMenu(self)
    elseif GetCursorInfo() then dropOn(self) end
  end)
  b:SetScript("OnDragStart", function(self)
    if InCombatLockdown() then return end
    local e = KF.Cell(self.key, self.mod, current)
    if not e then return end
    KF.SetCell(self.key, self.mod, nil, current)
    KF.Rebuild()
    ClearCursor()
    if e.kind == "item" then pcall(C_Item and C_Item.PickupItem or PickupItem, e.id)
    else pcall(C_Spell and C_Spell.PickupSpell or PickupSpell, e.id) end
  end)
  b:SetScript("OnEnter", cellOnEnter)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function makeMacroButton(parent)
  local b = square(parent, 0.1, 0.08, 0.02, 1, 0.6, 0.1)
  b:RegisterForDrag("LeftButton")
  local function pick(self)
    if InCombatLockdown() then return end
    local idx = GetMacroIndexByName(KF.MacroName(self.key, current))
    if idx and idx > 0 then ClearCursor(); PickupMacro(idx) end
  end
  b:SetScript("OnDragStart", pick)
  b:SetScript("OnClick", pick)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Macro " .. KF.MacroName(self.key, current))
    if current == 2 then
      GameTooltip:AddLine("Goes on main bar page 2, on the button " .. self.key .. " presses. Use Place on bars to put it there.", 1, 1, 1, true)
    else
      GameTooltip:AddLine("Drag this onto the bar button you press with " .. self.key
        .. " (or use Place on bars). Its icon changes while you hold a modifier.", 1, 1, 1, true)
    end
    local idx = GetMacroIndexByName(KF.MacroName(self.key, current))
    local body = idx and idx > 0 and select(3, GetMacroInfo(idx))
    if body then
      GameTooltip:AddLine(" ")
      for line in body:gmatch("[^\n]+") do GameTooltip:AddLine(line, 0.7, 0.7, 0.7, true) end
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function makeKeyLabel(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(44, CELL)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  b.text:SetPoint("RIGHT", -4, 0)
  b:RegisterForClicks("RightButtonUp")
  b:SetScript("OnClick", function(self)
    if not notInCombat() then return end
    if KF.RowHasAny(self.key) and not IsShiftKeyDown() then
      KF.Print("Shift + right-click to remove " .. self.key .. " and its spells.")
      return
    end
    KF.RemoveKey(self.key)
    KF.LayoutUI()
    KF.Rebuild()
  end)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:SetText("Key " .. self.key)
    local cur = GetBindingAction(self.key)
    GameTooltip:AddLine((cur and cur ~= "") and ("Presses: " .. cur) or "Not bound to anything yet.", 1, 1, 1, true)
    GameTooltip:AddLine("Right-click to remove this row.", 0.6, 0.6, 1, true)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function getRow(i)
  if rows[i] then return rows[i] end
  local row = { cells = {} }
  row.label = makeKeyLabel(UI)
  for _, m in ipairs(KF.MODS) do row.cells[#row.cells + 1] = makeCell(UI, m) end
  row.macro = makeMacroButton(UI)
  rows[i] = row
  return row
end

---------------------------------------------------------------------------------------------
-- Layout and refresh
---------------------------------------------------------------------------------------------
function KF.LayoutUI()
  if not UI then return end
  local keys = DBk().keys
  for i, key in ipairs(keys) do
    local row = getRow(i)
    local y = Y0 - 16 - (i - 1) * ROWH
    row.key = key
    row.label.key = key
    row.label.text:SetText(key)
    row.label:SetPoint("TOPRIGHT", UI, "TOPLEFT", X0 - 6, y)
    row.label:Show()
    for c, cell in ipairs(row.cells) do
      cell.key = key
      cell:SetPoint("TOPLEFT", UI, "TOPLEFT", X0 + (c - 1) * (CELL + GAP), y)
      cell:Show()
    end
    row.macro.key = key
    row.macro:SetPoint("TOPLEFT", UI, "TOPLEFT", X0 + #KF.MODS * (CELL + GAP) + 14, y)
  end
  for i = #keys + 1, #rows do
    rows[i].label:Hide(); rows[i].macro:Hide()
    for _, c in ipairs(rows[i].cells) do c:Hide() end
  end
  UI:SetHeight(-Y0 + 16 + #keys * ROWH + 96)
  KF.RefreshUI()
end

function KF.RefreshUI()
  if not UI or not UI:IsShown() then return end
  UI.status:SetText(KF.pending and "|cffff8040Changes apply when combat ends.|r" or "")
  UI.lock:SetChecked(DBk().opts.lockPage and true or false)
  local alt = KF.AltEnabled()
  local sw = KF.DB().alt.switch
  UI.switch.icon:SetTexture(sw and KF.SpellIcon(sw.id) or nil)
  for _, t in ipairs(UI.tabs) do
    local on = t.layout == current
    t:SetAlpha(on and 1 or 0.55); t.sel:SetShown(on)
  end
  UI.tabs[2]:SetText(alt and ("Second bar: " .. (KF.SwitchName() or "?")) or "Second bar")
  UI.tabs[2]:SetEnabled(alt)
  local page = GetActionBarPage and GetActionBarPage() or 1
  UI.pageText:SetText(alt and ("Showing now: " .. (page == KF.DB().alt.page and "second bar" or "normal bar")) or "")
  for i, key in ipairs(DBk().keys) do
    local row = rows[i]
    if not row then KF.LayoutUI(); return end
    local usable = current == 1 or KF.OnMainBar(key)
    row.label:SetAlpha(usable and 1 or 0.35)
    for _, c in ipairs(row.cells) do
      local e = KF.Cell(key, c.mod, current)
      local inherited = false
      if not e and current == 2 then e = KF.Cell(key, c.mod, 1); inherited = e ~= nil end
      c:SetAlpha(usable and 1 or 0.3)
      if e and e.kind == "none" then
        c.icon:SetTexture(nil)
        c:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
        c.badge:SetText("|cff888888x|r")
      elseif e then
        c.icon:SetTexture(e.kind == "item" and KF.ItemIcon(e.id) or KF.SpellIcon(e.id) or 134400)
        c.icon:SetDesaturated(inherited); c.icon:SetAlpha(inherited and 0.4 or 1)
        local t = e.target or "auto"
        if t == "auto" then t = e.help and "smart" or "none" end
        if t == "smart" or t == "self" then c:SetBackdropBorderColor(0.3, 0.85, 0.4, 1)
        elseif t == "cursor" then c:SetBackdropBorderColor(0.4, 0.6, 1, 1)
        else c:SetBackdropBorderColor(0.8, 0.35, 0.35, 1) end
        c.badge:SetText(e.leave and "|cffffd200*|r" or "")
        if inherited then c:SetBackdropBorderColor(0.3, 0.3, 0.35, 1) end
      else
        c.icon:SetTexture(nil)
        c:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
        c.badge:SetText("")
      end
    end
    local idx = GetMacroIndexByName(KF.MacroName(key, current))
    if idx and idx > 0 and KF.EffectiveRow(key, current) and usable then
      row.macro.icon:SetTexture((select(2, GetMacroInfo(idx))) or 134400)
      row.macro:Show()
    else
      row.macro:Hide()
    end
  end
end

local function build()
  if UI then return end
  local width = X0 + #KF.MODS * (CELL + GAP) + 14 + CELL + 16
  width = math.max(width, 400)
  UI = CreateFrame("Frame", "KeyForgeFrame", UIParent, "BackdropTemplate")
  UI:SetWidth(width)
  UI:SetPoint("CENTER", 220, 0)
  UI:SetFrameStrata("HIGH")
  UI:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
  UI:SetBackdropColor(0.04, 0.04, 0.06, 0.96)
  UI:SetBackdropBorderColor(0.45, 0.3, 0.1, 1)
  UI:EnableMouse(true); UI:SetMovable(true); UI:SetClampedToScreen(true)
  UI:RegisterForDrag("LeftButton")
  UI:SetScript("OnDragStart", UI.StartMoving)
  UI:SetScript("OnDragStop", UI.StopMovingOrSizing)
  UI:SetScript("OnShow", function() KF.RefreshUI() end)
  UI:Hide()
  tinsert(UISpecialFrames, "KeyForgeFrame")

  local logo = UI:CreateTexture(nil, "ARTWORK")
  logo:SetSize(22, 22); logo:SetPoint("TOPLEFT", 12, -9)
  logo:SetTexture("Interface\\AddOns\\KeyForge\\Media\\icon")
  local title = UI:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("LEFT", logo, "RIGHT", 6, 0)
  title:SetText("|cffff9a1fKey|rForge")
  local close = CreateFrame("Button", nil, UI, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)

  local book = CreateFrame("Button", nil, UI, "UIPanelButtonTemplate")
  book:SetSize(100, 22); book:SetPoint("TOPLEFT", 14, -38)
  book:SetText("Spellbook"); book:SetScript("OnClick", openSpellbook)

  local add = CreateFrame("EditBox", nil, UI, "InputBoxTemplate")
  add:SetSize(56, 20); add:SetPoint("LEFT", book, "RIGHT", 16, 0)
  add:SetAutoFocus(false); add:SetMaxLetters(12)
  local addBtn = CreateFrame("Button", nil, UI, "UIPanelButtonTemplate")
  addBtn:SetSize(70, 22); addBtn:SetPoint("LEFT", add, "RIGHT", 4, 0)
  addBtn:SetText("Add key")
  local function doAdd()
    if not notInCombat() then return end
    local ok, err = KF.AddKey(add:GetText())
    if ok then add:SetText(""); add:ClearFocus(); KF.LayoutUI() else KF.Print(err) end
  end
  addBtn:SetScript("OnClick", doAdd)
  add:SetScript("OnEnterPressed", doAdd)
  add:SetScript("OnEscapePressed", add.ClearFocus)

  -- second bar: tabs, the switch spell, Place on bars
  UI.tabs = {}
  for i, label in ipairs({ "Normal bar", "Second bar" }) do
    local t = CreateFrame("Button", nil, UI, "UIPanelButtonTemplate")
    t:SetSize(i == 1 and 96 or 170, 22)
    t:SetPoint("TOPLEFT", 14 + (i - 1) * 102, -68)
    t:SetText(label)
    t.layout = i
    t.sel = t:CreateTexture(nil, "OVERLAY")
    t.sel:SetColorTexture(1, 0.6, 0.1, 1); t.sel:SetHeight(2)
    t.sel:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 4, -1); t.sel:SetPoint("TOPRIGHT", t, "BOTTOMRIGHT", -4, -1)
    t:SetScript("OnClick", function() current = i; KF.RefreshUI() end)
    UI.tabs[i] = t
  end
  UI.switch = square(UI, 0.08, 0.08, 0.1, 0.6, 0.4, 0.9)
  UI.switch:SetSize(24, 24)
  UI.switch:SetPoint("LEFT", UI.tabs[2], "RIGHT", 8, 0)
  UI.switch:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local function setSwitch(self, button)
    if not notInCombat() then return end
    local db = KF.DB()
    if button == "RightButton" then
      db.alt.switch = nil; current = 1
      KF.Rebuild(); KF.SyncPage(); return
    end
    local t, _, _, id = GetCursorInfo()
    if t ~= "spell" or not id then
      KF.Print("Drop the spell that switches bars here (for example Shadowform).")
      return
    end
    ClearCursor()
    db.alt.switch = { id = id, name = KF.SpellName(id) }
    KF.Rebuild(); KF.SyncPage()
    KF.Print("Second bar on: it shows while you have " .. (KF.SpellName(id) or "that buff") .. ". Fill the Second bar tab, then click Place on bars.")
  end
  UI.switch:SetScript("OnReceiveDrag", function(self) setSwitch(self, "LeftButton") end)
  UI.switch:SetScript("OnClick", setSwitch)
  UI.switch:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Switch spell")
    GameTooltip:AddLine("Drop the buff spell that should show your second bar (main bar page 2), for example Shadowform. "
      .. "Casting it from a KeyForge key flips the bar, in combat too. Right-click to turn the second bar off.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  UI.switch:SetScript("OnLeave", function() GameTooltip:Hide() end)
  UI.pageText = UI:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  UI.pageText:SetPoint("TOPLEFT", UI.tabs[1], "BOTTOMLEFT", 0, -6)
  local place = CreateFrame("Button", nil, UI, "UIPanelButtonTemplate")
  place:SetSize(110, 22); place:SetPoint("TOPRIGHT", -14, -38)
  place:SetText("Place on bars")
  place:SetScript("OnClick", function() KF.PlaceOnBars(); KF.RefreshUI() end)
  place:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Place on bars")
    GameTooltip:AddLine("Puts each key's macro on the button that key presses, replacing what's there. "
      .. "Second bar macros go on main bar page 2.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  place:SetScript("OnLeave", function() GameTooltip:Hide() end)

  for i, m in ipairs(KF.MODS) do
    local h = UI:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetPoint("BOTTOM", UI, "TOPLEFT", X0 + (i - 1) * (CELL + GAP) + CELL / 2, Y0 - 12)
    h:SetText(m.label)
  end
  local mh = UI:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  mh:SetPoint("BOTTOM", UI, "TOPLEFT", X0 + #KF.MODS * (CELL + GAP) + 14 + CELL / 2, Y0 - 12)
  mh:SetText("Macro")

  UI.lock = CreateFrame("CheckButton", nil, UI, "UICheckButtonTemplate")
  UI.lock:SetSize(24, 24)
  UI.lock:SetPoint("BOTTOMLEFT", 10, 34)
  local lockText = UI:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  lockText:SetPoint("LEFT", UI.lock, "RIGHT", 2, 0)
  lockText:SetText("Lock the main bar page (no Shift + wheel paging)")
  UI.lock:SetScript("OnClick", function(self)
    if not notInCombat() then self:SetChecked(not self:GetChecked()); return end
    DBk().opts.lockPage = self:GetChecked() and true or false
    KF.LockPaging()
  end)

  local help = UI:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  help:SetPoint("BOTTOMLEFT", 14, 12); help:SetPoint("RIGHT", UI, "RIGHT", -14, 0)
  help:SetJustifyH("LEFT")
  help:SetText("Drag spells onto cells, right-click for options. Drag the orange macro icon onto your bar button for that key.")

  UI.status = UI:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  UI.status:SetPoint("TOPRIGHT", place, "BOTTOMRIGHT", 0, -36)
end

function KF.ToggleUI()
  build()
  if UI:IsShown() then UI:Hide() else KF.LayoutUI(); UI:Show(); KF.RefreshUI() end
end
