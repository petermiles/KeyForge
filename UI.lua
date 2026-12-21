-- KeyForge window: one row per key, one column per modifier, drag and drop.
local _, KF = ...

local CELL, GAP, ROWH = 32, 6, 36
local X0, Y0 = 60, -92
local UI
local rows = {}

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
  KF.SetCell(btn.key, btn.mod, e)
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
  local e = KF.Cell(btn.key, btn.mod)
  if not e then return end
  if not (MenuUtil and MenuUtil.CreateContextMenu) then
    if notInCombat() then KF.SetCell(btn.key, btn.mod, nil); KF.Rebuild() end
    return
  end
  MenuUtil.CreateContextMenu(btn, function(_, root)
    root:CreateTitle(cellTitle(btn) .. ": " .. (e.kind == "item" and "item" or (KF.SpellName(e.id) or e.name or "?")))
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
      if notInCombat() then KF.SetCell(btn.key, btn.mod, nil); KF.Rebuild() end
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
  local e = KF.Cell(btn.key, btn.mod)
  GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
  if e then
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
    local e = KF.Cell(self.key, self.mod)
    if not e then return end
    KF.SetCell(self.key, self.mod, nil)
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
    local idx = GetMacroIndexByName(KF.MacroName(self.key))
    if idx and idx > 0 then ClearCursor(); PickupMacro(idx) end
  end
  b:SetScript("OnDragStart", pick)
  b:SetScript("OnClick", pick)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Macro " .. KF.MacroName(self.key))
    GameTooltip:AddLine("Drag this onto the bar button you press with " .. self.key
      .. ". Its icon changes while you hold a modifier.", 1, 1, 1, true)
    local idx = GetMacroIndexByName(KF.MacroName(self.key))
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
  for i, key in ipairs(DBk().keys) do
    local row = rows[i]
    if not row then KF.LayoutUI(); return end
    for _, c in ipairs(row.cells) do
      local e = KF.Cell(key, c.mod)
      if e then
        c.icon:SetTexture(e.kind == "item" and KF.ItemIcon(e.id) or KF.SpellIcon(e.id) or 134400)
        local t = e.target or "auto"
        if t == "auto" then t = e.help and "smart" or "none" end
        if t == "smart" or t == "self" then c:SetBackdropBorderColor(0.3, 0.85, 0.4, 1)
        elseif t == "cursor" then c:SetBackdropBorderColor(0.4, 0.6, 1, 1)
        else c:SetBackdropBorderColor(0.8, 0.35, 0.35, 1) end
        c.badge:SetText(e.leave and "|cffffd200*|r" or "")
      else
        c.icon:SetTexture(nil)
        c:SetBackdropBorderColor(0.3, 0.3, 0.35, 1)
        c.badge:SetText("")
      end
    end
    local idx = GetMacroIndexByName(KF.MacroName(key))
    if idx and idx > 0 and KF.RowHasAny(key) then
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
  UI = CreateFrame("Frame", "KeyForgeFrame", UIParent, "BackdropTemplate")
  UI:SetWidth(math.max(width, 360))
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
  lockText:SetText("Keep the main bar on page 1 (no Shift + wheel paging)")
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
  UI.status:SetPoint("LEFT", addBtn, "RIGHT", 10, 0)
end

function KF.ToggleUI()
  build()
  if UI:IsShown() then UI:Hide() else KF.LayoutUI(); UI:Show(); KF.RefreshUI() end
end
