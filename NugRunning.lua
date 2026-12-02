local addonName, helpers = ...

local NugRunning = CreateFrame("Frame","NugRunning", UIParent)

NugRunning:SetScript("OnEvent", function(self, event, ...)
    return self[event](self, event, ...)
end)

local L = helpers.L
NugRunning.L = L

local isForever = WOW_PROJECT_ID == WOW_PROJECT_CAMELOT
local isClassic = WOW_PROJECT_ID == WOW_PROJECT_CLASSIC
local isMainline = WOW_PROJECT_ID == WOW_PROJECT_MAINLINE

--[[
local UnitSpellHaste = UnitSpellHaste
if apiLevel <= 2 then UnitSpellHaste = function() return 0 end end
if apiLevel == 3 then
    local GetCombatRatingBonus = GetCombatRatingBonus
    local CR_HASTE_SPELL = CR_HASTE_SPELL
    UnitSpellHaste = function() return GetCombatRatingBonus(CR_HASTE_SPELL) end
end
local GlobalGetSpecialization = C_SpecializationInfo and C_SpecializationInfo.GetSpecialization or _G.GetSpecialization
local GetSpecialization = apiLevel <= 3 and function() return nil end or GlobalGetSpecialization
]]
local LoadAddOn = LoadAddOn or C_AddOns.LoadAddOn


local NRunDB = nil
local config = NugRunningConfig
local spells = config.spells
local activations = config.activations
local cooldowns = config.cooldowns
local itemcooldowns = config.itemcooldowns
local event_timers = config.event_timers
local nameplates
local simplePandemic = true
local pixelperfect = helpers.pixelperfect

local DeprecatedUnitAura = function(unitToken, index, filter)
    local auraData = C_UnitAuras.GetAuraDataByIndex(unitToken, index, filter);
    if not auraData then
        return nil;
    end

    return AuraUtil.UnpackAuraData(auraData);
end

local UnitAura = UnitAura or DeprecatedUnitAura

local CVBuffBars = {}
local CVCooldownFrames = {}
NugRunning.timers = CVBuffBars
NugRunning.helpers = helpers

local defaultFont = "AlegreyaSans-Medium"
local defaultShowLocalNames = false
do
    local locale = GetLocale()
    if locale == "zhTW" or locale == "zhCN" or locale == "koKR" then
        defaultFont = LibStub("LibSharedMedia-3.0").DefaultMedia["font"]
        defaultShowLocalNames = true
        -- "預設" - zhTW
        -- "默认" - zhCN
        -- "기본 글꼴" - koKR
    end
end
local LSM = LibStub("LibSharedMedia-3.0")

LSM:Register("statusbar", "Aluminium", [[Interface\AddOns\NugRunning\statusbar.tga]])
LSM:Register("font", "AlegreyaSans-Medium", [[Interface\AddOns\NugRunning\AlegreyaSans-Medium.ttf]],  GetLocale() ~= "enUS" and 15)
LSM:Register("font", "OpenSans Bold", [[Interface\AddOns\NugRunning\OpenSans-Bold.ttf]], GetLocale() ~= "enUS" and 15)

local defaults = {
    --[[
    anchors = {
        main = {
            point = "CENTER",
            parent = "UIParent",
            to = "CENTER",
            x = 0,
            y = 0,
        },
        secondary = {
            point = "CENTER",
            parent = "UIParent",
            to = "CENTER",
            x = -200,
            y = 0,
        },
    },
    groups = {
        player = { order = 1, name = "player", gap = 10, alpha = 1, anchor = "main" },
        target = { order = 2, name = "target", gap = 10, alpha = 1, anchor = "main"},
        buffs = { order = 3, name = "buffs", gap = 25, alpha = 1, anchor = "main"},
        offtargets = { order = 4, name = "offtargets", gap = 6, alpha = .7, anchor = "main"},
        procs = { order = 1, name = "procs", gap = 10, alpha = .8, anchor = "secondary"},
    },
    ]]
    shouldStyleBars = true,
    shouldStyleIcons = true,
    borderTypeIcon = "STATUSBAR",
    disableIconDebuffBorder = true,
    activeAuraColor = { 1, 0.8, 0.5, 1 },
    barBackgroundMultiplier = 0.3,
    hideCooldownAbove = "FULL",
    cooldownFont = { font = "Friz Quadrata TT", size = 22, outline = true, alpha = 1 },
    defaultBarColor = {234/255, 117/255, 59/255},
    enableFixedDurations = false,

    viewerSettings = {
        BuffBarCooldownViewer = {
            growthDirection = "UP",
            dynamicLayout = true,
            staticSize = true,
        },
        BuffIconCooldownViewer = {
            -- growthDirection = "DOWN",
            dynamicLayout = true,
            staticSize = true,
        },
        EssentialCooldownViewer = {
            -- growthDirection = "DOWN",
            staticSize = true,
        },
        UtilityCooldownViewer = {
            -- growthDirection = "DOWN",
            staticSize = true,
        },
    },
    width = 150,
    height = 28,
    simplePandemic = true,
    borderType = "UIDEBUFF",
    borderTypeBarIcon = "UIDEBUFF",
    np_height = 7,
    np_width = 74,
    np_xoffset = 0,
    np_yoffset = 0,
    -- localNames = defaultShowLocalNames,
    leaveGhost = true,
    nameplates = true,
    textureName = "Aluminium",
    nptextureName = "Aluminium",
    nameFont = { font = defaultFont, size = 11, alpha = 0.5, outline = false },
    timeFont = { font = "Friz Quadrata TT", size = 11, alpha = 1, outline = false },
    stackFont = { font = "Friz Quadrata TT", size = 12, outline = true },
}


local MergeTable = helpers.MergeTable
local RemoveDefaultsPreserve = helpers.RemoveDefaultsPreserve
local RemoveDefaults = helpers.RemoveDefaults
local SetupDefaults = helpers.SetupDefaults
NugRunning.SetupDefaults = SetupDefaults
NugRunning.RemoveDefaults = RemoveDefaults
NugRunning.RemoveDefaultsPreserve = RemoveDefaultsPreserve
NugRunning.MergeTable = MergeTable

NugRunning:RegisterEvent("ADDON_LOADED")
NugRunning:RegisterEvent("COOLDOWN_VIEWER_DATA_LOADED")
NugRunning:RegisterEvent("PLAYER_LOGOUT")
function NugRunning.ADDON_LOADED(self,event, loadedAddon)
    if loadedAddon ~= addonName then return end
    self:UnregisterEvent("ADDON_LOADED")

    NRunDB_Global = NRunDB_Global or {}
    NRunDB_Char = NRunDB_Char or {}
    NRunDB_Global.charspec = NRunDB_Global.charspec or {}
    local user = UnitName("player").."@"..GetRealmName()
    if NRunDB_Global.charspec[user] then
        NRunDB = NRunDB_Char
    else
        NRunDB = NRunDB_Global
    end
    NugRunning.db = NRunDB

    SetupDefaults(NRunDB, defaults)

    NugRunningConfigCustom = NugRunningConfigCustom or {}

    NugRunningConfigMerged = CopyTable(NugRunningConfig)

    local _, class = UnitClass("player")
    local categories = {"spells", "cooldowns", "activations", "casts"}
    if not NugRunningConfigCustom[class] then NugRunningConfigCustom[class] = {} end

    local function fixRemovedDefaultSpells(customConfig, defaultConfig)
        if not (customConfig and defaultConfig) then return end
        local toRemove = {}
        for spellID, opts in pairs(customConfig) do
            local dopts = defaultConfig[spellID]
            if not dopts and not opts.name then
                table.insert(toRemove, spellID)
            elseif opts.name then -- then it's a is probably an added spell
                opts.isAdded = true -- making sure it's marked as added
            end
        end
        for _, spellID in ipairs(toRemove) do
            customConfig[spellID] = nil
        end
    end

    local globalConfig = NugRunningConfigCustom["GLOBAL"]
    if globalConfig then
        for _, category in ipairs(categories) do
            fixRemovedDefaultSpells(globalConfig[category], config[category])
        end
    end
    MergeTable(NugRunningConfigMerged, globalConfig)
    local classConfig = NugRunningConfigCustom[class]
    if classConfig then
        for _, category in ipairs(categories) do
            fixRemovedDefaultSpells(classConfig[category], config[category])
        end
    end
    MergeTable(NugRunningConfigMerged, classConfig)
    config = NugRunningConfigMerged
    spells = config.spells
    activations = config.activations
    cooldowns = config.cooldowns
    itemcooldowns = config.itemcooldowns
    event_timers = config.event_timers

    -- filling up ranks for spells and casts
    local cloneIDs = {}
    local rankCategories = { "spells", "casts" }
    local tempTable = {}
    for _, category in ipairs(rankCategories) do
        table.wipe(tempTable)
        for spellID, opts in pairs(config[category]) do
            if not cloneIDs[spellID] and opts.clones then
                opts.clones[spellID] = nil -- Removing possible input of original spell ID into clone list
                for i, additionalSpellID in ipairs(opts.clones) do
                    tempTable[additionalSpellID] = opts
                    cloneIDs[additionalSpellID] = spellID
                end
            end
        end
        for spellID, opts in pairs(tempTable) do
            config[category][spellID] = opts
        end
    end
    config.spellClones = cloneIDs


    if not isClassic then NugRunning:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED") end
    NugRunning.ACTIVE_TALENT_GROUP_CHANGED = NugRunning.ReInitSpells
    -- NugRunning:RegisterEvent("PLAYER_TALENT_UPDATE")
    -- NugRunning.PLAYER_TALENT_UPDATE = NugRunning.ReInitSpells
    NugRunning.CHARACTER_POINTS_CHANGED = NugRunning.ReInitSpells
    NugRunning.SPELLS_CHANGED = NugRunning.ReInitSpells
    NugRunning:RegisterEvent("CHARACTER_POINTS_CHANGED")
    NugRunning:RegisterEvent("SPELLS_CHANGED")

    NugRunning:RegisterEvent("PLAYER_TOTEM_UPDATE")
    NugRunning:RegisterEvent("BAG_UPDATE_COOLDOWN")

    NugRunning:ReInitSpells()

    NugRunning:StartGhostManager()

    if NRunDB.nameplates then
        --[[
        local found
        for _, opts in pairs(config.spells) do
            if opts.nameplates then found = true; break end
        end
        if found then
            NugRunning:DoNameplates()
            nameplates = NugRunningNameplates
        end
        ]]
    end


    NugRunning:UpdateCooldownFontObjects()
    NugRunning:InitializeFormatters()

    --[[
    NugRunning.anchors = {}
    for name, opts in pairs(NRunDB.anchors) do
        local anchor = NugRunning:CreateAnchor(name, opts)
        NugRunning.anchors[name] = anchor
    end
    ]]

    SLASH_NUGRUNNING1= "/nugrunning"
    SLASH_NUGRUNNING2= "/nrun"
    SlashCmdList["NUGRUNNING"] = NugRunning.SlashCmd


    local f = CreateFrame('Frame', nil, SettingsPanel or InterfaceOptionsFrame)
    f:SetScript('OnShow', function(self)
        self:SetScript('OnShow', nil)
        LoadAddOn('NugRunningOptions')
    end)
end

function NugRunning.PLAYER_LOGOUT(self, event)
    RemoveDefaults(NRunDB, defaults)
end



-- MARK: CDM INIT
function NugRunning:COOLDOWN_VIEWER_DATA_LOADED(event)
    self:Init()
end
function NugRunning:Init()
    if self.db.shouldStyleBars then
        self:InstallBarHooks(BuffBarCooldownViewer)
    end
    if self.db.shouldStyleIcons then
        self:InstallCooldownHooks(EssentialCooldownViewer)
        self:InstallCooldownHooks(UtilityCooldownViewer)
        self:InstallCooldownHooks(BuffIconCooldownViewer)
    end
end


local function SafeLayout(self, growthDirectionUp, layoutFramesGoingRight)
    -- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_SharedXML/LayoutFrame.lua#L541
    -- This below is a train free version of :Layout()

    layoutFramesGoingRight = layoutFramesGoingRight or self.layoutFramesGoingRight

    local layoutChildren = self:GetLayoutChildren();

    -- Multipliers determine the direction the layout grows for grid layouts
    -- Positive means right/up
    -- Negative means left/down
    local xMultiplier = layoutFramesGoingRight and 1 or -1;
    local yMultiplier = growthDirectionUp and 1 or -1;

    -- Create the grid layout according to whether we are horizontal or vertical
    local layout;
    if self.isHorizontal then
        layout = GridLayoutUtil.CreateStandardGridLayout(self.stride, self.childXPadding, self.childYPadding, xMultiplier, yMultiplier);
    else
        layout = GridLayoutUtil.CreateVerticalGridLayout(self.stride, self.childXPadding, self.childYPadding, xMultiplier, yMultiplier);
    end

    -- Need to change where the frames anchor based on how the layout grows
    local anchorPoint;
    if growthDirectionUp then
        anchorPoint = layoutFramesGoingRight and "BOTTOMLEFT" or "BOTTOMRIGHT";
    else
        anchorPoint = layoutFramesGoingRight and "TOPLEFT" or "TOPRIGHT";
    end

    if self.paddingToLast then
        layout.primaryPaddingStrategy = GridLayoutUtilPrimaryPaddingStrategy.AllSpacingToLast;
    end

    -- Apply the layout and then update our size
    GridLayoutUtil.ApplyGridLayout(layoutChildren, AnchorUtil.CreateAnchor(anchorPoint, self, anchorPoint), layout);
end

local VERTICAL_MIRROR_POINTS =
{
	["TOPLEFT"] = "BOTTOMLEFT",
	["TOP"] = "BOTTOM",
	["TOPRIGHT"] = "BOTTOMRIGHT",
	["BOTTOMLEFT"] = "TOPLEFT",
	["BOTTOM"] = "TOP",
	["BOTTOMRIGHT"] = "TOPRIGHT",
	["CENTER"] = "CENTER", -- Mirrored only along x and y offsets.
	["LEFT"] = "LEFT", -- Mirrored only  along x and y offsets.
	["RIGHT"] = "RIGHT", -- Mirrored only along x and y offsets.
};
local HORIZONTAL_MIRROR_POINTS =
{
	["TOPLEFT"] = "TOPRIGHT",
	["LEFT"] = "RIGHT",
	["BOTTOMLEFT"] = "BOTTOMRIGHT",
	["TOPRIGHT"] = "TOPLEFT",
	["RIGHT"] = "LEFT",
	["BOTTOMRIGHT"] = "BOTTOMLEFT",
	["CENTER"] = "CENTER", -- Mirrored only along x and y offsets.
	["TOP"] = "TOP", -- Mirrored only along x and y offsets.
	["BOTTOM"] = "BOTTOM", -- Mirrored only along x and y offsets.
};


local layoutUpdatePending = false
local function SafeDynamicLayout(self)
    layoutUpdatePending = false

    local viewerName = self:GetName()
    local layoutChildren = self:GetLayoutChildren();

    local stride = self.stride
    local isHorizontal = self.isHorizontal
    local layoutFramesGoingRight = not isHorizontal or (isHorizontal and self.iconDirection == Enum.CooldownViewerIconDirection.Right);
    local layoutFramesGoingUp = not isHorizontal and self.iconDirection == Enum.CooldownViewerIconDirection.Right;

    local growthDirectionOverride = NRunDB.viewerSettings[viewerName].growthDirection
    if growthDirectionOverride == "UP" then
        layoutFramesGoingUp = true
    end

    local childXPadding = self.childXPadding
    local childYPadding = self.childYPadding
    local yMultiplier = layoutFramesGoingUp and 1 or -1;
    local xMultiplier = layoutFramesGoingRight and 1 or -1;

    -- print("Icon Padding", self.iconPadding, "Additional", self:GetAdditionalPaddingOffset())


    -- So in Blizzard's Code it's like this, when vertical turn direction CCW 90deg and going RIGHT means going UP
        -- itemContainerFrame.layoutFramesGoingRight = not self.isHorizontal or (self.isHorizontal and self.iconDirection == Enum.CooldownViewerIconDirection.Right);
        -- itemContainerFrame.layoutFramesGoingUp = not self.isHorizontal and self.iconDirection == Enum.CooldownViewerIconDirection.Right;

    -- And the iconPadding is what user sets in the Edit Mode, GetAdditionalPaddingOffset is always -4
        -- local padding = self.iconPadding + self:GetAdditionalPaddingOffset();
        -- itemContainerFrame.childXPadding = padding;
        -- itemContainerFrame.childYPadding = padding;

    local anchorPoint;
    if layoutFramesGoingUp then
        anchorPoint = layoutFramesGoingRight and "BOTTOMLEFT" or "BOTTOMRIGHT";
    else
        anchorPoint = layoutFramesGoingRight and "TOPLEFT" or "TOPRIGHT";
    end

    local prev
    local lineCount = 1
    local prevRowFirstFrame
    for i, frame in ipairs(layoutChildren) do
        local isActive = frame:IsShown()
        -- if frame.Bar then
        --     print(i, frame, frame.layoutIndex, frame.Bar.Name:GetText(), isActive, "isHorizontal", isHorizontal)
        -- end
        -- print("Doing", i, "LineCount", lineCount, "Stride", stride)
        frame:ClearAllPoints()

        if isActive then
            if isHorizontal then
                if not prev then
                    frame:SetPoint(anchorPoint, self, anchorPoint, 0, 0)
                    prevRowFirstFrame = frame
                elseif lineCount == stride + 1 then
                    frame:SetPoint(anchorPoint, prevRowFirstFrame, VERTICAL_MIRROR_POINTS[anchorPoint], 0, childYPadding*yMultiplier)
                    prevRowFirstFrame = frame
                    lineCount = 1
                else
                    frame:SetPoint(anchorPoint, prev, HORIZONTAL_MIRROR_POINTS[anchorPoint], childXPadding*xMultiplier, 0)
                end
            else
                if not prev then
                    frame:SetPoint(anchorPoint, self, anchorPoint, 0, 0)
                    prevRowFirstFrame = frame
                elseif lineCount == stride + 1 then
                    frame:SetPoint(anchorPoint, prevRowFirstFrame, HORIZONTAL_MIRROR_POINTS[anchorPoint], childXPadding*xMultiplier, 0)
                    prevRowFirstFrame = frame
                    lineCount = 1
                else
                    frame:SetPoint(anchorPoint, prev, VERTICAL_MIRROR_POINTS[anchorPoint], 0, childYPadding*yMultiplier)
                end
            end
            lineCount = lineCount + 1
            prev = frame
        end
    end
end

local DynamicViewers = {"BuffBarCooldownViewer", "BuffIconCooldownViewer"}
local function ForceDynamicLayoutUpdateOnBuffs()
    -- SafeDynamicLayout(BuffIconCooldownViewer)
    -- SafeDynamicLayout(BuffBarCooldownViewer)
    for i, viewerName in ipairs(DynamicViewers) do
        local enabledDynamicLayout = NRunDB.viewerSettings[viewerName].dynamicLayout
        if enabledDynamicLayout then
            SafeDynamicLayout(_G[viewerName])
        end
    end
end

local function DynamicLayoutUpdateOnBuffs()
    if not layoutUpdatePending then return end
    ForceDynamicLayoutUpdateOnBuffs()
end

local function ScheduleDynamicLayoutUpdate()
    layoutUpdatePending = true
    C_Timer.After(0, DynamicLayoutUpdateOnBuffs)
end

-- Can't hook these event callbacks in a good way on viewers, so using next frame update
function NugRunning:BAG_UPDATE_COOLDOWN(event)
    ScheduleDynamicLayoutUpdate()
end
function NugRunning:PLAYER_TOTEM_UPDATE(event)
    ScheduleDynamicLayoutUpdate()
end


-- MARK: BUFFBAR Viewer Hooks
local hookedViewers = {}
function NugRunning:InstallBarHooks(viewer)
    -- Viewer becomes visible/hidden when CDM gets turned on in the blizz settings or during fresh login cold start
    -- COLD START:
    -- COOLDOWN_VIEWER_DATA_LOADED
    -- 2x OnAcquireItemFrame
    -- THEN Viewer Frame gets Shown
    -- 4x OnAcquireItemFrame

    -- RELOAD START:
    -- COOLDOWN_VIEWER_DATA_LOADED
    -- Viewer is already Shown and enabled
    -- So have to style the existing bars

    -- Also these bars never get :Released()
    -- They're essentially reserved once and then always stay "active" in the Frame Pool
    -- Even if not active in the CDM
    -- That's why viewer.itemFramePool:EnumerateActive() iterates over all frames
    -- viewer:HookScript("OnShow", function(self)
    --     print("Show()")
    -- end)

    -- viewer:HookScript("OnHide", function(self)
    --     print("Hide()")
    -- end)

    -- BuffBarCooldownViewer is always loaded and pesent on launch, even if disabled in the Settings
    if BuffBarCooldownViewer then
        -- print("Installing hooks on", viewer:GetName())
        hooksecurefunc(BuffBarCooldownViewer, "OnAcquireItemFrame", function(self, itemFrame)
            -- print(string.format("|cff00ffff%s|r", "DIRECT OnAcquireItemFrame"))
            NugRunning:StyleBarItemFrame(itemFrame)
        end)

        -- hooksecurefunc(BuffBarCooldownViewerMixin, "OnAcquireItemFrame", function(self, frame)
        --     print(string.format("|cff00ff00%s|r", "MIXIN"))
        --     print(self:GetName(), frame:GetName())
        -- end)

        for itemFrame in viewer.itemFramePool:EnumerateActive() do
            -- print(string.format("|cff00ffff%s|r", "Styling"), itemFrame)
            NugRunning:StyleBarItemFrame(itemFrame)
        end


        -- Reanchor Vanilla Pandemic Frame (they come from a separate frame pool)
        -- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_CooldownViewer/CooldownViewer.lua#L2130
        -- hooksecurefunc(BuffBarCooldownViewer, "AnchorPandemicStateFrame", function(self, pandemicFrame, itemFrame)

        -- end)
        -- hooksecurefunc(BuffBarCooldownViewer, "HidePandemicStateFrame", function(self, itemFrame)
        --     print(itemFrame, "HidePandemicStateFrame")
        -- end)
        -- hooksecurefunc(BuffBarCooldownViewer, "SetupPandemicStateFrameForItem", function(self, itemFrame)
        --     print(itemFrame, "SetupPandemicStateFrameForItem")
        -- end)

        local viewerName = viewer:GetName()
        local enabledDynamicLayout = NRunDB.viewerSettings[viewerName].dynamicLayout

        if enabledDynamicLayout then
            hooksecurefunc(viewer, "OnUnitAura", function(self, unit, unitAuraUpdateInfo)
                SafeDynamicLayout(self)
            end)

            hooksecurefunc(viewer, "OnPlayerTargetChanged", function(self)
                SafeDynamicLayout(self)
            end)
        end

        hooksecurefunc(viewer, "RefreshLayout", function(self, cooldownIDs)
            -- print(self:GetName(), "RefreshLayout")
            -- print(viewer:GetName(), "Icon Direction", self.iconDirection)
            -- print(viewer:GetName(), "Icon Going up", self.layoutFramesGoingUp )

            -- if growthDirectionUp then
            --     self.layoutFramesGoingUp = true -- taint
            --     self:Layout()
            -- end

            if enabledDynamicLayout then
                SafeDynamicLayout(self)
            else
                local growthDirectionUp = NRunDB.viewerSettings[viewerName].growthDirection == "UP"
                if growthDirectionUp then
                    SafeLayout(self, growthDirectionUp, self.layoutFramesGoingRight)
                end
            end

            -- local firstFrame = viewer.itemFramePool:EnumerateActive()()
            local staticViewerSize = NRunDB.viewerSettings[viewerName].staticSize
            if staticViewerSize then
                local scale = self.iconScale
                local w = self:GetBarWidth()*scale
                local eh = 30
                local stride = 3
                local h = ((eh*stride)+(self.childYPadding*(stride-1)))*scale
                self:SetSize(w,h)
            end
        end)

        hookedViewers[viewer] = true
    end
end

-- MARK: UTIL functions
local function GetRectTexCoords(rectX, rectY, rectWidth, rectHeight)
    local left   = rectX / 1
    local right  = (rectX + rectWidth) / 1
    local top    = rectY / 1
    local bottom = (rectY + rectHeight) / 1

    return left, right, top, bottom
end

-- MARK: BORDER SWAP
local function UpdateFrameBorder(self, borderType, offsetMod)
    local border = self.Border or self:CreateTexture(nil, "BACKGROUND")
    offsetMod = offsetMod or 0
    self.Border = border
    if borderType == "2PX" then
        border:SetDrawLayer("BACKGROUND", -2)
        local offset = pixelperfect(2, self)
        border:SetTexture("Interface\\BUTTONS\\WHITE8X8")
        border:SetTextureSliceMargins(0,0,0,0)
        border:SetVertexColor(0,0,0, 0.5)
        border:SetPoint("TOPLEFT", -offset, offset)
        border:SetPoint("BOTTOMRIGHT", offset, -offset)

    elseif borderType == "NONE" then
        self.Border:Hide()

    elseif borderType == "1PX" then
        border:SetDrawLayer("BACKGROUND", -2)
        local offset = pixelperfect(1, self)
        border:SetTexture("Interface\\BUTTONS\\WHITE8X8")
        border:SetTextureSliceMargins(0,0,0,0)
        border:SetVertexColor(0,0,0, 1)
        border:SetPoint("TOPLEFT", -offset, offset)
        border:SetPoint("BOTTOMRIGHT", offset, -offset)

    elseif borderType == "ROUNDED" then
        border:SetDrawLayer("OVERLAY", 3)
        local offset = pixelperfect(1, self)
        border:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\border_rounded")
        border:SetVertexColor(0,0,0, 1)
        border:SetTextureSliceMargins(5,5,5,5)
        border:SetPoint("TOPLEFT", -offset, offset)
        border:SetPoint("BOTTOMRIGHT", offset, -offset)

    elseif borderType == "STATUSBAR" then
        border:SetDrawLayer("OVERLAY", 3)
        local offset = pixelperfect(3+offsetMod, self)
        border:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\border_statusbar_slicing")
        border:SetVertexColor(1,1,1, 1)
        border:SetTextureSliceMargins(5,5,5,5)
        border:SetPoint("TOPLEFT", -offset, offset)
        border:SetPoint("BOTTOMRIGHT", offset, -offset)

    elseif borderType == "STATUSBARDARK" then
        border:SetDrawLayer("OVERLAY", 3)
        local offset = pixelperfect(3+offsetMod, self)
        border:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\border_statusbar_slicing")
        border:SetVertexColor(0.7,0.7,0.7, 1)
        border:SetTextureSliceMargins(5,5,5,5)
        border:SetPoint("TOPLEFT", -offset, offset)
        border:SetPoint("BOTTOMRIGHT", offset, -offset)

    elseif borderType == "BUTTONLIST" then
        border:SetDrawLayer("OVERLAY", 3)
        local offset = pixelperfect(5.5+offsetMod, self)
        border:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\buttonlist")
        border:SetVertexColor(1,1,1, 1)
        border:SetTextureSliceMargins(14,14,14,14)
        border:SetPoint("TOPLEFT", -offset, offset)
        border:SetPoint("BOTTOMRIGHT", offset, -offset)

    elseif borderType == "UIDEBUFF" then
        border:SetDrawLayer("OVERLAY", 3)
        local offset = pixelperfect(2+offsetMod, self)
        border:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\uidebuff")
        border:SetVertexColor(0.25,0.25,0.25, 1)
        border:SetTextureSliceMargins(9,9,9,9)
        border:SetPoint("TOPLEFT", -offset, offset)
        border:SetPoint("BOTTOMRIGHT", offset, -offset)

    elseif borderType == "THINBORDER" then
        border:SetDrawLayer("OVERLAY", 3)
        local offset = pixelperfect(4+offsetMod, self)
        border:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\ThinBorder")
        border:SetVertexColor(0.4,0.4,0.4, 1)
        border:SetTextureSliceMargins(5,5,5,5)
        border:SetPoint("TOPLEFT", -offset, offset)
        border:SetPoint("BOTTOMRIGHT", offset, -offset)
    end
end

local GetFontSettings = function(labelName)
	local s = NugRunning.db[labelName]
    if not s then return defaultFont, 14, 1, "OUTLINE" end
	return LSM:Fetch("font", s.font), s.size, s.alpha, s.outline
end


function NugRunning:UpdateAllCVBuffBars()
    for itemFrame in pairs(CVBuffBars) do
        NugRunning:StyleBarItemFrame(itemFrame, true) -- force re-styling
    end
    -- BuffBarCooldownViewer:RefreshLayout()
end

function NugRunning:ToggleCDM()
    -- This is a taint free way to manually trigger a layout refresh on veiwers
    if InCombatLockdown() then return end
    local cdmEnabled = GetCVar("cooldownViewerEnabled")
    if cdmEnabled == "1" then
        SetCVar("cooldownViewerEnabled", "0")
        SetCVar("cooldownViewerEnabled", "1")
    end
end


local function ChangeToCustomBarColor(frame)
    local spellID = frame:GetBaseSpellID() -- Just use this one
    if not issecretvalue(spellID) and spellID then
        local opts = spells[spellID]
        if opts then
            frame.Bar.BarBG2:SetTexture("Interface\\BUTTONS\\WHITE8X8")
            local color = opts.color
            if color then
                frame.Bar.BarBG2:SetVertexColor(unpack(color))
                frame.Bar.Pip:SetVertexColor(unpack(color))
                return true
            end
        end
    end
end

-- MARK: BUFFBAR Hooks
function NugRunning:StyleBarItemFrame(frame, force)
    if CVBuffBars[frame] and not force then return end
    -- if frame.isNugRunningStyled and not force then return end
    CVBuffBars[frame] = true
    frame.isNugRunningStyled = true

    -- frame.includeAsLayoutChildWhenHidden = false
    -- frame.allowHideWhenInactive = false

    -- /dump BuffBarCooldownViewer.itemFramePool:EnumerateActive()()


    -- Whole bar item fram is 220x30
    -- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_CooldownViewer/CooldownViewer.xml#L209
    -- Icon is 30x30 anchored to LEFT
    -- Bar is 19px height, anchored to Icon's RIGHT +2, and to the parent frame's RIGHT
    -- Bar Vanilla Bar Width is 220 - 30 - 2 = 188

    local texture = LSM:Fetch("statusbar", NugRunning.db.textureName)
    local white = "Interface\\BUTTONS\\WHITE8X8"

    local bar = frame.Bar
    local icon = frame.Icon

    local height = pixelperfect(self.db.height, frame)
    -- print("bar scale", bar:GetEffectiveScale())
    -- print("viewer scale", bar:GetParent():GetEffectiveScale())
    bar:SetHeight(height)

    simplePandemic = self.db.simplePandemic


    local centerSpellNameText = true

    local nameText = bar.Name
    local nameFont, nameSize, nameAlpha, nameOutline = GetFontSettings("nameFont")
    nameText:SetFont(nameFont, nameSize, nameOutline and "OUTLINE" or nil)
    nameText:SetAlpha(nameAlpha or 1)

    if centerSpellNameText then
        nameText:SetWidth(bar:GetWidth()*0.8)
        nameText:SetJustifyH("CENTER")
        nameText:ClearAllPoints()
        nameText:SetWordWrap(false)
        nameText:SetPoint("CENTER", bar, "CENTER", 0, 0)
    end


    local timeText = bar.Duration
    local timeFont, timeSize, timeAlpha, timeOutline = GetFontSettings("timeFont")
    timeText:SetFont(timeFont, timeSize, timeOutline and "OUTLINE" or nil)
    timeText:SetJustifyH("RIGHT")
    timeText:SetAlpha(timeAlpha or 1)

    local stackText = icon.Applications
    local stackFont, stackSize = GetFontSettings("stackFont")
    stackText:SetFont(stackFont, stackSize, "OUTLINE")
    stackText:ClearAllPoints()
    stackText:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT",2,4)


    bar:SetStatusBarTexture(white)
    bar:SetStatusBarColor(1,1,1, 0.2)
    local barTex = bar:GetStatusBarTexture()
    barTex:SetBlendMode("ADD")

    -- bar.BarBG:ClearAllPoints()
    -- bar.BarBG:SetAllPoints(bar)
    -- bar.BarBG:SetTexture(texture)
    -- bar.BarBG:SetVertexColor(0.2, 0.2, 0.2)
    -- Just hiding the vanilla background because it's weird
    bar.BarBG:Hide()

    bar.Pip:SetBlendMode("ADD")
    bar.Pip:SetDrawLayer("OVERLAY", 5)
    bar.Pip:SetTexture("Interface\\AddOns\\NugRunning\\spark")
    bar.Pip:SetHeight(height)
    bar.Pip:SetWidth(height)
    bar.Pip:SetVertexColor(1,0.8,0.5)
    bar.Pip:ClearAllPoints()
    bar.Pip:SetPoint("CENTER", barTex, "RIGHT", 0,0)

    local shaded = bar._NRShaded or bar:CreateTexture(nil, "ARTWORK")
    shaded:SetTexture(white)
    local mul = math.max(1-NRunDB.barBackgroundMultiplier, 0.4)
    shaded:SetVertexColor(0,0,0, mul)
    shaded:SetPoint("BOTTOMLEFT", barTex, "BOTTOMRIGHT", 0, 0)
    shaded:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, 0)
    bar._NRShaded = shaded

        local pandemicOverlay = bar.NRPandemic or bar:CreateTexture(nil, "ARTWORK")
        -- pandemicOverlay:SetTexture(white)
        -- pandemicOverlay:SetBlendMode("ADD")
        -- pandemicOverlay:SetVertexColor(1,0,0, 0.35)
        -- pandemicOverlay:SetAllPoints(barTex)
        pandemicOverlay:SetVertexColor(1,0,0)
        pandemicOverlay:SetWidth(5)
        pandemicOverlay:SetPoint("TOPRIGHT", icon, "TOPLEFT",0,0)
        pandemicOverlay:SetPoint("BOTTOMRIGHT", icon, "BOTTOMLEFT",0,0)

        pandemicOverlay:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\border_rounded")
        pandemicOverlay:SetTexCoord(0, 0.08, 0, 1)
        pandemicOverlay:Hide()
        bar.NRPandemic = pandemicOverlay
        -- pandemicOverlay:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
        -- pandemicOverlay:SetPoint("BOTTOMRIGHT", barTex, "BOTTOMRIGHT", 0, 0)
    -- if not simplePandemic then
    --     if bar.NRPandemic then bar.NRPandemic:Hide() end
    -- end



    UpdateFrameBorder(bar, self.db.borderType)



    local iconTexture, maskTexture, overlayTex = icon:GetRegions()
    -- maskTexture:Hide()
    overlayTex:Hide()
    -- iconTexture:SetTexCoord(0.05, 0.95, 0.05, 0.95)



    local bg2 = bar.BarBG2 or bar:CreateTexture(nil, "BACKGROUND")
    bg2:SetAllPoints(bar)
    -- bg2:SetVertexColor(0.2, 0.2, 0.2)
    local coords = { 0.519, 0.590, 0.001, 0.050 }
    bg2:SetTexCoord(GetRectTexCoords(unpack(coords)))
    bar.BarBG2 = bg2


    local overlay = bar.TextureOverlay or bar:CreateTexture(nil, "OVERLAY")
    overlay:SetAllPoints(bar)
    overlay:SetTexture(texture)
    overlay:SetBlendMode("MOD")
    bar.TextureOverlay = overlay

    -- local mask = bar:CreateMaskTexture(nil, "OVERLAY", nil, 4)
    -- mask:SetAtlas("UI-CooldownManager-PandemicBorderBar-Mask", nil, nil, nil, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    -- mask:SetAllPoints(bar)
    -- bar:GetStatusBarTexture():AddMaskTexture(mask)
    -- bar.BarBG2:AddMaskTexture(mask)
    -- bar.Mask = mask
    -- <MaskTexture parentKey="Mask" atlas="UI-CooldownManager-PandemicBorderBar-Mask" vWrapMode="CLAMPTOBLACKADDITIVE" hWrapMode="CLAMPTOBLACKADDITIVE" setAllPoints="true">
    --     <MaskedTextures>
    --         <MaskedTexture childKey="Texture"/>
    --     </MaskedTextures>
    -- </MaskTexture>

    -- frame.DebuffBorder.Texture:SetAtlas("ui-debuff-border-poison-noicon")
    -- frame.DebuffBorder.Texture:SetTexture("Interface\\AddOns\\NugRunning\\border_statusbar_slicing")
    -- frame.DebuffBorder.Texture:SetVertexColor(0.5, 0.5, 0.5)
    -- frame.DebuffBorder.Texture:SetDesaturated(true)
    -- frame.DebuffBorder.Texture:ClearAllPoints()
    -- local offset = pixelperfect(2, frame)
    -- frame.DebuffBorder.Texture:SetPoint("TOPLEFT", -offset, offset)
    -- frame.DebuffBorder.Texture:SetPoint("BOTTOMRIGHT", offset, -offset)


    -- local iconBorder = icon:CreateTexture(nil, "ARTWOR)
    -- UpdateFrameBorder(icon, "BUTTONLIST", -2)
    local barIconBorderType = NugRunning.db.borderTypeBarIcon
    UpdateFrameBorder(icon, barIconBorderType, -2)
    if barIconBorderType == "1PX" or barIconBorderType == "2PX"then
        iconTexture:SetTexCoord(0.05, 0.95, 0.05, 0.95)
        maskTexture:Hide()
    else
        iconTexture:SetTexCoord(0, 1, 0, 1)
        maskTexture:Show()
    end


    -- Never repeat hooks even if forced restyle
    if force then return end

    hooksecurefunc(frame, "RefreshIconBorder", function(self)
        if not self.DebuffBorder then return end
        self.DebuffBorder:Hide()
        -- self.DebuffBorder:Show()
    end)

    if NRunDB.leaveGhost then
    hooksecurefunc(frame, "OnActiveStateChanged", function(self)
        if self.isActive then
            NugRunning:ClearGhost(self)
        else
            local spellID = self:GetBaseSpellID()
            if not spellID then return end
            local opts = spells[spellID]
            if opts then
                if opts.ghost then
                    NugRunning:Ghost(self, opts.ghost)
                end
            end
        end
    end)
    end

    if NRunDB.enableFixedDurations then
        hooksecurefunc(frame, "RefreshCooldownInfo", function(self)
            local pipTexture = self:GetPipTexture()
            local barFrame = self.Bar
            if pipTexture:IsShown() then -- Bar isn't infinite
                local spellID = frame:GetBaseSpellID()
                local opts = spells[spellID]
                if opts then
                    if opts.fixedlen then
                        barFrame:SetMinMaxValues(0, opts.fixedlen)
                    end
                end
            end
        end)
    end

    hooksecurefunc(frame, "ShowPandemicStateFrame", function(self)
        local pandemicFrame = self.PandemicIcon
        if not pandemicFrame then return end

        if simplePandemic then
            pandemicFrame.Texture:Hide()
            pandemicFrame.Border:Hide()
            if self.Bar.NRPandemic then self.Bar.NRPandemic:Show() end
        else
            if self.Bar.NRPandemic then self.Bar.NRPandemic:Hide() end
            -- pandemicFrame.Texture:Show()
            pandemicFrame.Texture:Hide()
            -- pandemicFrame.Texture:SetAlpha(0.5)
            pandemicFrame.Border:Show()
            -- pandemicFrame.Border:SetAlpha(0.5)

            local offset = pixelperfect(9, self)
            pandemicFrame:SetPoint("TOPLEFT", self.Bar, "TOPLEFT", -offset, offset);
            pandemicFrame:SetPoint("BOTTOMRIGHT", self.Bar, "BOTTOMRIGHT", offset, -offset);
        end

        -- self.DebuffBorder.Texture:SetAtlas("ui-debuff-border-bleed-noicon")
        -- self.DebuffBorder.Texture:SetVertexColor(1,1,1)
        -- self.DebuffBorder.Texture:SetDesaturated(false)
    end)
    hooksecurefunc(frame, "HidePandemicStateFrame", function(self)
        -- self.DebuffBorder.Texture:SetAtlas("ui-debuff-border-poison-noicon")
        -- self.DebuffBorder.Texture:SetVertexColor(0.5, 0.5, 0.5)
        -- self.DebuffBorder.Texture:SetDesaturated(true)

        -- print("HidePandemicStateFrame", self.Bar.Name:GetText())

        -- if self.Bar.NRPandemic then
            self.Bar.NRPandemic:Hide()
            -- self.Bar.Pip:SetVertexColor(1,0.8,0.5)
        -- end
    end)

    --[[
    hooksecurefunc(frame, "SetBarContent", function(self, barContent)
        local iconFrame = self:GetIconFrame();

        if barContent == Enum.CooldownViewerBarContent.IconAndName then
            self:GetBarFrame():SetPoint("LEFT", iconFrame, "RIGHT", 1, 0);
        elseif barContent == Enum.CooldownViewerBarContent.IconOnly then
            self:GetBarFrame():SetPoint("LEFT", iconFrame, "RIGHT", 1, 0);
        -- elseif barContent == Enum.CooldownViewerBarContent.NameOnly then
            -- self:GetBarFrame():SetPoint("LEFT", iconFrame, "LEFT", 0, 0);
        end
    end)]]


    hooksecurefunc(icon.Icon, "SetTexture", function(self, textureID)
        local frame = self:GetParent():GetParent()

        if NugRunning.debug then
        -- print("ID", spellID, issecretvalue(spellID), frame.Bar.Name:GetText())
        -- print("frame.spellID", frame.spellID, issecretvalue(frame.spellID))
        -- print("frame.auraSpellID", frame.auraSpellID, issecretvalue(frame.auraSpellID)) -- This becomes secret value
        -- print("frame.cooldownID", frame.cooldownID, issecretvalue(frame.cooldownID))
        -- print("frame:GetSpellID()", frame:GetSpellID(), issecretvalue(frame:GetSpellID()), frame.Bar.Name:GetText())
            print("frame:GetBaseSpellID()", frame:GetBaseSpellID(), issecretvalue(frame:GetBaseSpellID()), C_Spell.GetSpellName(frame:GetBaseSpellID()))
        -- print("SetTexture", textureID, issecretvalue(textureID))
        end

        if ChangeToCustomBarColor(frame) then return end

        local color = NugRunning.db.defaultBarColor
        frame.Bar.BarBG2:SetTexture("Interface\\BUTTONS\\WHITE8X8")
        frame.Bar.BarBG2:SetVertexColor(unpack(color))
        frame.Bar.Pip:SetVertexColor(unpack(color))
        return
        -- Sample the icon
        -- frame.Bar.BarBG2:SetVertexColor(1,1,1,1)
        -- frame.Bar.Pip:SetVertexColor(1,0.8,0.5)
        -- frame.Bar.BarBG2:SetTexture(textureID)
    end)

    hooksecurefunc(icon.Icon, "SetAtlas", function(self, assetID)
        local frame = self:GetParent():GetParent()

        if ChangeToCustomBarColor(frame) then return end


        local color = NugRunning.db.defaultBarColor
        frame.Bar.BarBG2:SetTexture("Interface\\BUTTONS\\WHITE8X8")
        frame.Bar.BarBG2:SetVertexColor(unpack(color))
        frame.Bar.Pip:SetVertexColor(unpack(color))
        return
        -- Sample the icon
        -- frame.Bar.BarBG2:SetVertexColor(1,1,1,1)
        -- frame.Bar.Pip:SetVertexColor(1,0.8,0.5)
        -- frame.Bar.BarBG2:SetAtlas(assetID)
    end)
end



function NugRunning:UpdateAllCVCooldownIcons()
    for itemFrame in pairs(CVCooldownFrames) do
        NugRunning:StyleCooldownItemFrame(itemFrame, true)
    end
    -- This taints
    -- EssentialCooldownViewer:RefreshLayout()
    -- UtilityCooldownViewer:RefreshLayout()
    -- BuffIconCooldownViewer:RefreshLayout()
end



-- MARK: Formatters

local cooldownFormatter = C_StringUtil.CreateNumericRuleFormatter()
function NugRunning:InitializeFormatters()
    local hideAbove = NugRunning.db.hideCooldownAbove

    cooldownFormatter:ClearBreakpoints()
    local nextFormatString = "|cffff3333%d|r"
    cooldownFormatter:AddBreakpoint({
        threshold = 0,
        format = nextFormatString,
        step = 1,
        -- rounding = Enum.NumericRuleFormatRounding.Up
    })

    nextFormatString = "%d"
    if hideAbove == "SHORT" then nextFormatString = "" end
    cooldownFormatter:AddBreakpoint({
        threshold = 3,
        format = nextFormatString,
        step = 1,
        -- rounding = Enum.NumericRuleFormatRounding.Up
    })
    if nextFormatString == "" then return end


    nextFormatString = "%d"
    if hideAbove == "MID" then nextFormatString = "" end
    cooldownFormatter:AddBreakpoint({
        threshold = 10,
        format = nextFormatString,
        step = 1,
        -- rounding = Enum.NumericRuleFormatRounding.Up
    })
    if nextFormatString == "" then return end

    nextFormatString = "|cffbbbbbb%d|r"
    if hideAbove == "LONG" then nextFormatString = "" end
    cooldownFormatter:AddBreakpoint({
        threshold = 30,
        format = nextFormatString,
        step = 1,
        -- rounding = Enum.NumericRuleFormatRounding.Up
    })
    if nextFormatString == "" then return end

    -- Format for timers 60 seconds and above (divides by 60 to display floored minutes: "2m")
    cooldownFormatter:AddBreakpoint({
        threshold = 60,
        format = "|cffbbbbbb%dm|r",
        components = {
            { div = 60 } -- Divides the hidden time value by 60 before applying the string format
        },
        step = 1,
        rounding = Enum.NumericRuleFormatRounding.Down
    })
end



local NORMAL_FONT_NAME = "NugRunningCVCountdownFontNormal"
local RED_FONT_NAME = "NugRunningCVCountdownFontRed"
local NORMAL_FONT_NAME_SMALL = "NugRunningCVCountdownFontNormalSmall"
local RED_FONT_NAME_SMALL = "NugRunningCVCountdownFontRedSmall"
local countdownFontNormal = CreateFont(NORMAL_FONT_NAME)
local countdownFontRed = CreateFont(RED_FONT_NAME)
local countdownFontNormalSmall = CreateFont(NORMAL_FONT_NAME_SMALL)
local countdownFontRedSmall = CreateFont(RED_FONT_NAME_SMALL)
function NugRunning:UpdateCooldownFontObjects()
    local cooldownFont, cooldownFontSize, cooldownFontAlpha, cooldownFontOutline = GetFontSettings("cooldownFont")
    countdownFontNormal:SetFont(cooldownFont, cooldownFontSize, cooldownFontOutline and "OUTLINE" or nil)
    countdownFontNormal:SetAlpha(cooldownFontAlpha or 1)

    countdownFontRed:SetFont(cooldownFont, cooldownFontSize, cooldownFontOutline and "OUTLINE" or nil)
    countdownFontRed:SetAlpha(cooldownFontAlpha or 1)
    countdownFontRed:SetTextColor(1, 0.3, 0.3)

    countdownFontNormalSmall:SetFont(cooldownFont, cooldownFontSize-8, cooldownFontOutline and "OUTLINE" or nil)
    countdownFontNormalSmall:SetAlpha(cooldownFontAlpha or 1)

    countdownFontRedSmall:SetFont(cooldownFont, cooldownFontSize-8, cooldownFontOutline and "OUTLINE" or nil)
    countdownFontRedSmall:SetAlpha(cooldownFontAlpha or 1)
    countdownFontRedSmall:SetTextColor(1, 0.3, 0.3)
end


-- MARK: ProcGlow
local LibCustomGlow = LibStub("LibCustomGlow-1.0")
local glowOptions = {
    key = "NugRunning",
    startAnim = false
}
local glowFrames = {}
-- Looks like LCG is buggy and on repeated Starts it overlaps effects,
-- so i'm making sure myself every frame only glows once
local function LCG_ProcGlow_Start(self, skipBirth, prio)
    prio = prio or 10
    glowOptions.startAnim = not skipBirth
    if not glowFrames[self] then
        LibCustomGlow.ProcGlow_Start(self, glowOptions)
        -- LibCustomGlow.ProcGlow_Start(self)
        glowFrames[self] = prio
    end
end
local function LCG_ProcGlow_Hide(self, prio)
    prio = prio or 10
    if glowFrames[self] then
        local existingPrio = glowFrames[self]
        if prio < existingPrio then return end
        LibCustomGlow.ProcGlow_Stop(self, glowOptions.key)
        -- LibCustomGlow.ProcGlow_Stop(self)
        glowFrames[self] = nil
    end
end



-- MARK: COOLDOWN Hooks
function NugRunning:StyleCooldownItemFrame(frame, force)
    if CVCooldownFrames[frame] and not force then return end
    -- if frame.isNugRunningStyled and not force then return end
    CVCooldownFrames[frame] = true
    frame.isNugRunningStyled = true

    -- /dump EssentialCooldownViewer.itemFramePool:EnumerateActive()()

    local white = "Interface\\BUTTONS\\WHITE8X8"


    local iconTexture, maskTexture, overlayTex = frame:GetRegions()
    maskTexture:Hide()
    overlayTex:Hide()



    iconTexture:ClearAllPoints()
    iconTexture:SetPoint("CENTER")
    local iconSize = pixelperfect(frame:GetWidth()*0.86, frame)
    iconTexture:SetSize(iconSize, iconSize)
    iconTexture:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    maskTexture:SetAllPoints(iconTexture)
    -- overlayTex:ClearAllPoints()
    overlayTex:SetPoint("TOPLEFT", iconTexture, "TOPLEFT", -6, 5)
    overlayTex:SetPoint("BOTTOMRIGHT", iconTexture, "BOTTOMRIGHT", 6, -5)


    -- Standard Cooldown Frame
    -- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_FrameXMLUtil/Mainline/Cooldown.xml


    -- Need a separate frame for border to put it above cooldown frame on the framelevel
    local borderFrame = frame.Border or CreateFrame("Frame", nil, frame)
    borderFrame:SetAllPoints(iconTexture)
    borderFrame:SetFrameLevel(5)
    frame.Border = borderFrame

    local cooldownIconBorderType = NugRunning.db.borderTypeIcon
    UpdateFrameBorder(borderFrame, cooldownIconBorderType)
    if cooldownIconBorderType == "1PX" or cooldownIconBorderType == "2PX"then
        borderFrame:SetFrameLevel(1)
    else
        borderFrame:SetFrameLevel(5)
    end
    if cooldownIconBorderType == "ROUNDED" or cooldownIconBorderType == "BUTTONLIST" or cooldownIconBorderType == "NONE" then
        iconTexture:SetTexCoord(0.02, 0.98, 0.02, 0.98)
    else
        iconTexture:SetTexCoord(0.1, 0.9, 0.1, 0.9)
    end

    if cooldownIconBorderType == "NONE" then
        iconTexture:SetTexCoord(0, 1, 0, 1)
        maskTexture:Show()
        overlayTex:Show()
    end

    local cooldown = frame.Cooldown
    cooldown:ClearAllPoints()
    cooldown:SetAllPoints(iconTexture)
    cooldown:SetUseCircularEdge(false)
    -- cooldown:SetSwipeTexture("", 0,0,0, 0.64) -- default cooldown values
    cooldown:SetSwipeTexture(white, 1,1,1, 0.64)
    cooldown:SetEdgeTexture("Interface\\AddOns\\NugRunning\\Textures\\ActiveEdge")
    cooldown:SetCountdownFormatter(cooldownFormatter)
    -- GameFontHighlightHugeOutline -- seems to be the default font object for CC
    -- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_Fonts_Shared/Mainline/FontStyles.xml
    -- cooldown:SetCountdownFont("GameFontHighlightHugeOutline")
    if frame:GetParent() == UtilityCooldownViewer then
        cooldown:SetCountdownFont(NORMAL_FONT_NAME_SMALL)
        cooldown.isUtility = true
    else
        cooldown:SetCountdownFont(NORMAL_FONT_NAME)
    end
    -- print(frame:GetParent():GetName(), frame:GetScale())



    -- print(frame:GetFrameLevel(), borderFrame:GetFrameLevel(), cooldown:GetFrameLevel())
    -- cooldown:SetEdgeTexture("Interface\\Cooldown\\edge")
    -- cooldown:SetEdgeTexture("")
    -- cooldown:SetCountdownFont("NugRunningCVCountdownFont")
    -- cooldown:SetHideCountdownNumbers(true)

    -- cooldown:SetDrawBling(true)


    -- local bar = frame.Bar or CreateFrame("StatusBar", nil, frame)
    -- bar:SetStatusBarTexture(white)
    -- bar:SetStatusBarColor(1,1,1,0.3)
    -- frame.Bar = bar

    local activeAuraOverlay = frame.activeAuraOverlay or frame:CreateTexture(nil, "OVERLAY", nil, 4)
    activeAuraOverlay:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\AuraHighlight.tga")
    activeAuraOverlay:SetBlendMode("ADD")
    activeAuraOverlay:SetVertexColor(0,1,0)
    activeAuraOverlay:SetAlpha(0.35)
    -- activeAuraOverlay:SetAlpha(0)
    activeAuraOverlay:SetAllPoints(iconTexture)
    frame.activeAuraOverlay = activeAuraOverlay
    activeAuraOverlay:Hide()

    local activeAuraOverlayBorder = frame.activeAuraOverlayBorder or frame:CreateTexture(nil, "OVERLAY", nil, 4)
    activeAuraOverlayBorder:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\ThinBorder")
    -- activeAuraOverlayBorder:SetBlendMode("ADD")
    activeAuraOverlayBorder:SetVertexColor(0,1,0)
    activeAuraOverlayBorder:SetAlpha(1)
    activeAuraOverlayBorder:SetTextureSliceMargins(5,5,5,5)
    activeAuraOverlayBorder:Hide()

    -- activeAuraOverlayBorder:SetAllPoints(frame)
    local offset = pixelperfect(3, frame)
    activeAuraOverlayBorder:SetPoint("TOPLEFT", iconTexture, "TOPLEFT", -offset, offset);
    activeAuraOverlayBorder:SetPoint("BOTTOMRIGHT", iconTexture, "BOTTOMRIGHT", offset, -offset);
    frame.activeAuraOverlayBorder = activeAuraOverlayBorder


    -- Never repeat hooks even if forced restyle
    if force then return end



    hooksecurefunc(frame.Cooldown, "SetCooldown", function(self)
        self.isActive = true
    end)
    hooksecurefunc(frame.Cooldown, "Clear", function(self)
        self.isActive = false
    end)

    local viewer = frame:GetParent()
    if viewer == BuffIconCooldownViewer then
        frame.DebuffBorder:ClearAllPoints()
        offset = pixelperfect(5, frame)
        frame.DebuffBorder:SetFrameLevel(7)
        frame.DebuffBorder:SetPoint("TOPLEFT", iconTexture, "TOPLEFT", -offset, offset);
        frame.DebuffBorder:SetPoint("BOTTOMRIGHT", iconTexture, "BOTTOMRIGHT", offset, -offset);

        if frame.Applications then
            frame.Applications:SetFrameLevel(6)
        end

        hooksecurefunc(frame, "RefreshIconBorder", function(self)
            if self.DebuffBorder and NugRunning.db.disableIconDebuffBorder then
                self.DebuffBorder:Hide()
            end
        end)

        -- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_CooldownViewer/CooldownViewer.lua#L1412

        if NRunDB.leaveGhost then
        hooksecurefunc(frame, "OnActiveStateChanged", function(self)
            -- This is a post hook so at this point frame is already hidden
            -- print(self:GetName(), "OnActiveStateChanged", spellID, self.isActive)
            if self.isActive then
                -- NugRunning:OnCooldownActivated(frame)
                NugRunning:ClearGhost(self)
                LCG_ProcGlow_Hide(self, 1)

                --[[
                local spellID = self:GetBaseSpellID()
                if not spellID then return end
                local opts = spells[spellID]
                if opts then
                    if opts.hideIconActive then
                        self:Hide()
                        ScheduleDynamicLayoutUpdate()
                    end
                end
                ]]
            else
                -- NugRunning:OnCooldownDeactivated(frame)
                local spellID = self:GetBaseSpellID()
                if not spellID then return end
                local opts = spells[spellID]
                if opts then
                    if opts.ghost then
                        NugRunning:Ghost(self, opts.ghost)
                    end

                    if opts.glowIconInactive then
                        if self:IsShown() then
                            LCG_ProcGlow_Start(self, true, 1)
                        -- else
                            -- LCG_ProcGlow_Hide(self)
                        end
                    end
                end
            end
        end)
        end


        hooksecurefunc(frame, "RefreshCooldownInfo", function(self)
            local cooldownFrame = self:GetCooldownFrame();

            local spellID = self:GetBaseSpellID()
            if not spellID then return end
            local opts = spells[spellID]
            if opts then
                if opts.glowIcon and self.Cooldown.isActive then
                    LCG_ProcGlow_Start(self, true)
                else
                    LCG_ProcGlow_Hide(self)
                end
                -- local spellName = C_Spell.GetSpellName(spellID)
            end
            -- local expirationTime, duration, timeMod, paused = self:GetCooldownValues();
            -- print(expirationTime, duration, timeMod, paused, spellID, spellName)
        end)
    else
        if frame.CooldownFlash then
            frame.CooldownFlash:SetFrameLevel(6)
        end
        if frame.ChargeCount then -- CD Icon
            frame.ChargeCount:SetFrameLevel(6)
        end
        if frame.OutOfRange then --BuffIcons don't have it
            frame.OutOfRange:SetTexture("")
        end

        -- Elevate Actionvat Overlay
        hooksecurefunc(frame, "RefreshOverlayGlow", function(self, desiredShowStateFromEvent)
            if self.SpellActivationAlert then
                self.SpellActivationAlert:SetFrameLevel(7)
            end
        end)
        -- CooldownViewerCooldownItemMixin:CheckCacheCooldownValuesFromAura(timeNow)
        -- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_CooldownViewer/CooldownViewer.lua#L854
        hooksecurefunc(frame, "RefreshSpellCooldownInfo", function(self)
            local cooldownFrame = self:GetCooldownFrame();

            -- local spellID = self:GetBaseSpellID()
            -- if spellID then
                -- local spellName = C_Spell.GetSpellName(spellID)
                -- print(spellName, ":GetBaseSpellID()", spellID, ":GetSpellID()", self:GetSpellID())
            -- end

            -- cooldownFrame:Hide()

            -- local isActive = self.isActive -- parentFrame.isActive is very unreliable
            local isActive = cooldownFrame.isActive -- Which we get from cooldown frame hooks

            -- print("RefreshSpellCooldownInfo", isActive)

            self.activeAuraOverlay:Hide()
            self.activeAuraOverlayBorder:Hide()

            local bar = self.Bar
            if isActive then
                local isAuraOrTotem = self.cooldownSwipeColor == CooldownViewerConstants.ITEM_AURA_COLOR
                -- local isAuraOrTotem = self.wasSetFromAura

                local r,g,b,a = self.cooldownSwipeColor.r, self.cooldownSwipeColor.g, self.cooldownSwipeColor.b, self.cooldownSwipeColor.a
                -- print("isAuraOrTotem", isAuraOrTotem)
                if isAuraOrTotem then
                    -- r,g,b = 0,1,0
                    -- if self.pandemicActive then
                        -- r,b,b = 1,0,0
                    -- end
                    r,g,b,a = unpack(NugRunning.db.activeAuraColor)
                    cooldownFrame:SetDrawEdge(true);
                    cooldownFrame:SetEdgeColor(r,g,b, 1)
                    cooldownFrame:SetSwipeColor(0,0,0, 0.8);
                    self.activeAuraOverlayBorder:SetVertexColor(r,g,b)
                    self.activeAuraOverlay:SetVertexColor(r,g,b)
                    cooldownFrame:SetReverse(true)
                    cooldownFrame:SetUseCircularEdge(false)
                    self.activeAuraOverlay:Show()
                    self.activeAuraOverlayBorder:Show()
                else
                    cooldownFrame:SetDrawEdge(false);
                    cooldownFrame:SetReverse(false)
                end

                -- print("cooldownSwipeColor", issecretvalue(self.cooldownSwipeColor), issecretvalue(self.cooldownSwipeColor.r))
                -- cooldownFrame:SetDrawSwipe(self.cooldownShowSwipe);
                -- cooldownFrame:SetUseAuraDisplayTime(self.cooldownUseAuraDisplayTime);
                -- bar:SetStatusBarColor(r,g,b,a)
                -- CooldownFrame_Set(cooldownFrame, self.cooldownStartTime, self.cooldownDuration, self.cooldownEnabled, self.cooldownShowDrawEdge, self.cooldownModRate);
            --     local durationObj = C_DurationUtil.CreateDuration()
            --     durationObj:SetTimeFromStart(self.cooldownStartTime, self.cooldownDuration, self.cooldownModRate)
            --     bar:SetTimerDuration(durationObj)
            --     bar:Show()
            -- else
            --     bar:Hide()
            end
        end)
    end



    hooksecurefunc(frame, "ShowPandemicStateFrame", function(self)
        local pandemicFrame = self.PandemicIcon
        if not pandemicFrame then return end
        pandemicFrame.FX:Hide()
        -- pandemicFrame.Border:Hide()
        pandemicFrame.Border.Border:SetTexture("Interface\\AddOns\\NugRunning\\Textures\\ThinBorder")
        pandemicFrame.Border.Border:SetVertexColor(1,0,0)

        local offset = pixelperfect(3, pandemicFrame)
        pandemicFrame:SetPoint("TOPLEFT", self.Icon, "TOPLEFT", -offset, offset);
        pandemicFrame:SetPoint("BOTTOMRIGHT", self.Icon, "BOTTOMRIGHT", offset, -offset);
        pandemicFrame:SetFrameLevel(9);

        self.Cooldown:SetCountdownFont(self.Cooldown.isUtility and RED_FONT_NAME_SMALL or RED_FONT_NAME)

        -- self.CooldownFlash:Show()
        -- self.CooldownFlash.FlashAnim:Play()
        -- self.pandemicActive = true
        -- self.activeAuraOverlay:Show()
        -- self.activeAuraOverlayBorder:Show()
        -- self.activeAuraOverlay:SetVertexColor(1,0,0)
        -- self.activeAuraOverlayBorder:SetVertexColor(1,0,0)
        -- self.Cooldown:SetEdgeColor(1,0,0, 1)
    end)
    hooksecurefunc(frame, "HidePandemicStateFrame", function(self)
        self.Cooldown:SetCountdownFont(self.Cooldown.isUtility and NORMAL_FONT_NAME_SMALL or NORMAL_FONT_NAME)
        -- self.pandemicActive = false
        -- local isAuraOrTotem = self.cooldownSwipeColor == CooldownViewerConstants.ITEM_AURA_COLOR
        -- if isAuraOrTotem then
        --     self.activeAuraOverlay:SetVertexColor(0,1,0)
        --     self.activeAuraOverlayBorder:SetVertexColor(0,1,0)
        --     self.Cooldown:SetEdgeColor(0,1,0, 1)
        -- else
        --     self.activeAuraOverlay:Hide()
        --     self.activeAuraOverlayBorder:Hide()
        -- end
    end)


    --[[
    hooksecurefunc(frame, "SetBarContent", function(self, barContent)
        local iconFrame = self:GetIconFrame();

        if barContent == Enum.CooldownViewerBarContent.IconAndName then
            self:GetBarFrame():SetPoint("LEFT", iconFrame, "RIGHT", 1, 0);
        elseif barContent == Enum.CooldownViewerBarContent.IconOnly then
            self:GetBarFrame():SetPoint("LEFT", iconFrame, "RIGHT", 1, 0);
        -- elseif barContent == Enum.CooldownViewerBarContent.NameOnly then
            -- self:GetBarFrame():SetPoint("LEFT", iconFrame, "LEFT", 0, 0);
        end
    end)]]


    -- hooksecurefunc(icon.Icon, "SetTexture", function(self, textureID)
    -- end)

    -- hooksecurefunc(icon.Icon, "SetAtlas", function(self, assetID)
    -- end)
end




-- MARK: COOLDOWN Viewer Hooks
function NugRunning:InstallCooldownHooks(viewer)
    if viewer then
        -- print("Installing hooks on", viewer:GetName())
        hooksecurefunc(viewer, "OnAcquireItemFrame", function(self, itemFrame)
            -- print(string.format("|cff00ffff%s|r", "DIRECT OnAcquireItemFrame"))
            NugRunning:StyleCooldownItemFrame(itemFrame)
        end)

        for itemFrame in viewer.itemFramePool:EnumerateActive() do
            -- print(string.format("|cff00ffff%s|r", "Styling"), itemFrame)
            NugRunning:StyleCooldownItemFrame(itemFrame)
        end

        local viewerName = viewer:GetName()
        local enabledDynamicLayout = NRunDB.viewerSettings[viewerName].dynamicLayout

        if enabledDynamicLayout then
            hooksecurefunc(viewer, "OnUnitAura", function(self, unit, unitAuraUpdateInfo)
                -- print(self:GetName(), "OnUnitAura")
                SafeDynamicLayout(self)
            end)

            hooksecurefunc(viewer, "OnPlayerTargetChanged", function(self)
                SafeDynamicLayout(self)
            end)
        end


        hooksecurefunc(viewer, "RefreshLayout", function(self, cooldownIDs)
            -- if InCombatLockdown() and self:IsProtected() then return end

            if enabledDynamicLayout then
                SafeDynamicLayout(self)
            else
                local growthDirectionUp = NRunDB.viewerSettings[viewerName].growthDirection == "UP"
                if growthDirectionUp then
                    SafeLayout(self, growthDirectionUp, self.layoutFramesGoingRight)
                end
            end


            -- BuffIconCooldownViewer stride is always two because that's the minimum when unspecified
            local staticViewerSize = NRunDB.viewerSettings[viewerName].staticSize
            if staticViewerSize then
                local ew, eh = 40, 40

                local firstFrame = viewer.itemFramePool:EnumerateActive()()
                if firstFrame then
                    ew = firstFrame:GetWidth()
                    eh = firstFrame:GetHeight()
                end
                local scale = self.iconScale
                local stride = self.stride
                -- print(viewerName, stride)
                stride = 3

                local w,h
                if self.isHorizontal then
                    w = ((ew*stride)+(self.childXPadding*(stride-1)))*scale
                    h = eh*scale
                else
                    w = ew*scale
                    h = ((eh*stride)+(self.childYPadding*(stride-1)))*scale
                end

                self:SetSize(w,h)
            end
        end)


        -- Pandemic frame gets created from a viewer and assigned to the item.
        -- Then ItemMixin:ShowPandemicStateFrame() gets called and newly assigned pandemic frame is always at self.PandemicIcon
        -- After ItemMixin:HidePandemicStateFrame() self.PandemicIcon becomes nil
        -- So the following viewer hooks aren't needed, enough to hook Show/Hide on items
        -- Reanchor Vanilla Pandemic Frame
        -- https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_CooldownViewer/CooldownViewer.lua#L2130
        -- hooksecurefunc(viewer, "AnchorPandemicStateFrame", function(self, pandemicFrame, itemFrame)
        -- end)
        -- hooksecurefunc(viewer, "HidePandemicStateFrame", function(self, itemFrame)
        --     print(itemFrame, "HidePandemicStateFrame")
        -- end)
        -- hooksecurefunc(viewer, "SetupPandemicStateFrameForItem", function(self, itemFrame)
        --     print(itemFrame, "SetupPandemicStateFrameForItem")
        -- end)
        hookedViewers[viewer] = true
    end
end


-- MARK: GHOST Manager
local ghosts = {}

function NugRunning:Ghost(frame, ghostTime)
    local now = GetTime()
    if type(ghostTime) == "boolean" and ghostTime == true then ghostTime = 3 end
    ghosts[frame] = now + ghostTime

    frame:Show()
    if frame:GetParent() == BuffIconCooldownViewer then
        frame.Icon:SetDesaturated(true)
    else
        -- frame.Icon.Icon:SetDesaturated(true)
        -- After frame gets deactivated, it's kind of random whethere pandemic frame gets hidden or not
        -- This is a blizzard's bug that's present without NugRunning at all
        -- And not to mess with the pandemic frame pool and OnUpdate crap, i just show simple pandemic texture
        frame.Bar.NRPandemic:Show()
    end
end

function NugRunning:ClearGhost(frame)
    ghosts[frame] = nil

    if frame:GetParent() == BuffIconCooldownViewer then
        frame.Icon:SetDesaturated(false)
    else
        -- frame.Icon.Icon:SetDesaturated(false)
        frame.Bar.NRPandemic:Show()
    end
end


function NugRunning:StartGhostManager()
    if not NRunDB.leaveGhost then return end
    -- self:SetScript("OnUpdate", function(self, elapsed)

    -- local viewersNeedUpdating = {
    --     [BuffBarCooldownViewer] = false,
    --     [BuffIconCooldownViewer] = false,
    -- }
    C_Timer.NewTicker(0.25, function()
        local now = GetTime()
        local foundExpired = false
        for frame, expirationTime in pairs(ghosts) do
            if now > expirationTime then
                -- local frameViewer = frame:GetParent()
                -- viewersNeedUpdating[frameViewer] = true
                foundExpired = true
                NugRunning:ClearGhost(frame)
                frame:UpdateShownState()
            end
        end

        if foundExpired then
            ForceDynamicLayoutUpdateOnBuffs()
        end
    end)
end












function NugRunning.MakeName(self, opts, spellName, dstName)
    if NRunDB.targetTextEnabled and dstName ~= UnitName("player") then
        return dstName
    elseif NRunDB.spellTextEnabled then
        if NRunDB.localNames then
            return spellName
        elseif NRunDB.shortTextEnabled and opts.short then
            return opts.short
        else
            return opts.name
        end
    else
        return ""
    end
end


function NugRunning.ReInitSpells(self,event,arg1)
    --[[
    for id,opts in pairs(spells) do
        if type(opts) == "table" and opts.init then
            opts:init()
            opts.init_done = true
        end
    end
    for id, opts in pairs(event_timers) do
        if opts.init then
            opts:init()
            opts.init_done = true
        end
    end
    for id,opts in pairs(cooldowns) do
        if opts.init then
            opts:init()
            opts.init_done = true
        end
    end
    ]]
end


-- MARK: Console Commands

local function Colorize(hexColor, text)
    return "|cff" .. tostring(hexColor or 'ffffff') .. tostring(text) .. "|r"
end

local ParseOpts = function(str)
    local t = {}
    local capture = function(k,v)
        t[k:lower()] = tonumber(v) or v
        return ""
    end
    str:gsub("(%w+)%s*=%s*%[%[(.-)%]%]", capture):gsub("(%w+)%s*=%s*(%S+)", capture)
    return t
end

NugRunning.Commands = {
    ["gui"] = function(v)
        if InCombatLockdown() then
            print("[NugRunning] Can not open settings in combat")
            return
        end
        LoadAddOn('NugRunningOptions')
        if _G.NugRunningOptions.categoryID then
            Settings.OpenToCategory(_G.NugRunningOptions.categoryID)
        end
    end,

    ["check"] = function(v)
        NugRunning:PrintAllCooldownManagerSpells()
    end,

    ["listauras"] = function(v)
        local unit = v
        local h = false
        for i=1, 100 do
            local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
            if not aura then break end
            if not h then print("BUFFS:"); h = true; end
            print(string.format("    %s (id: %d) Duration: %s", aura.name, aura.spellId, aura.duration or "none" ))
        end
        h = false
        for i=1, 100 do
            local aura = C_UnitAuras.GetAuraDataByIndex(unit, i, "HARMFUL")
            if not aura then break end
            if not h then print("DEBUFFS:"); h = true; end
            print(string.format("    %s (id: %d) Duration: %s", aura.name, aura.spellId, aura.duration or "none" ))
        end
    end,
    ["set"] = function(v)
        local p = ParseOpts(v)
        NRunDB.width = p["width"] or NRunDB.width
        NRunDB.height = p["height"] or NRunDB.height
    end,
    ["debug"] = function()
        if not NugRunning.debug then
            NugRunning.debug = true
            print("[NugRunning] Enabled CDM Bar spell ID logging")
        else
            NugRunning.debug = false
            print("[NugRunning] Disabled CDM Bar spell ID logging")
        end
    end,
}

function NugRunning.SlashCmd(msg)
    local k,v = string.match(msg, "([%w%+%-%=]+) ?(.*)")
    if not k or k == "help" then print([[Usage:
        |cff00ff00/nrun gui|r
        |cff00ff00/nrun debug|r
        |cff00ff00/nrun listauras <unit>|r
        |cff00ff00/nrun check - check config against CDM spells|r
        |cff00ff00/nrun set|r width=150 height=20 growth=up/down
        ]]
    )end
    if NugRunning.Commands[k] then
        NugRunning.Commands[k](v)
    end

end

function NugRunning:CreateAnchor(name, opts)
    local f = CreateFrame("Frame",nil,UIParent)
    f:SetHeight(20)
    f:SetWidth(20)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:Hide()

    local t = f:CreateTexture(nil,"BACKGROUND")
    t:SetTexture("Interface\\Buttons\\UI-RadioButton")
    t:SetTexCoord(0,0.25,0,1)
    t:SetAllPoints(f)

    t = f:CreateTexture(nil,"BACKGROUND")
    t:SetTexture("Interface\\Buttons\\UI-RadioButton")
    t:SetTexCoord(0.25,0.49,0,1)
    t:SetVertexColor(1, 0, 0)
    t:SetAllPoints(f)

    local label = f:CreateFontString(nil,"ARTWORK")
    label:SetFontObject("GameFontNormal")
    label:SetText(string.format("%s ->", name))
    label:SetPoint("RIGHT", f, "LEFT", 0,0)

    if not NRunDB.anchors[name] then
        NRunDB.anchors[name] = { point = "CENTER", parent ="UIParent", to = "CENTER", x = 0, y = 0}
    end
    f.db_tbl = NRunDB.anchors[name]
    f:SetScript("OnMouseDown",function(self)
        self:StartMoving()
    end)
    f:SetScript("OnMouseUp",function(self)
            local pos = self.db_tbl
            self:StopMovingOrSizing();
            local point,_,to,x,y = self:GetPoint(1)
            pos.point = point
            pos.parent = "UIParent"
            pos.to = to
            pos.x = x
            pos.y = y
    end)

    local pos = f.db_tbl
    if not _G[pos.parent] then
        pos = { point = "CENTER", parent = "UIParent", to = "CENTER", x = 0, y = 0}
    end
    f:SetPoint(pos.point, pos.parent, pos.to, pos.x, pos.y)
    return f
end



-- MARK: /nrun check
function NugRunning:PrintAllCooldownManagerSpells()
    -- Ensure the Cooldown Viewer system is available
    if not C_CooldownViewer or not C_CooldownViewer.IsCooldownViewerAvailable() then
        print("Cooldown Manager is not available.")
        return
    end

    -- Categories available in WoW: Midnight (Patch 12.x)
    local categories = {
        { id = Enum.CooldownViewerCategory.Essential,             name = "Essential Cooldowns" },
        { id = Enum.CooldownViewerCategory.Utility,               name = "Utility Cooldowns" },
        { id = Enum.CooldownViewerCategory.TrackedBuff,           name = "Tracked Buffs (Icons)" },
        { id = Enum.CooldownViewerCategory.TrackedBar,            name = "Tracked Buffs (Bars)" },
        { id = Enum.CooldownViewerCategory.GroupBuff,             name = "Group Buffs" },
        { id = Enum.CooldownViewerCategory.SpecAgnosticEssential, name = "Spec-Agnostic Essential" },
        { id = Enum.CooldownViewerCategory.SpecAgnosticTracked,   name = "Spec-Agnostic Tracked" },
        { id = Enum.CooldownViewerCategory.EquipSlotEssential,    name = "Equipment Slot Essential" },
        { id = Enum.CooldownViewerCategory.EquipSlotTracked,      name = "Equipment Slot Tracked" },
    }

    local AllCDMSpellIDs = {}
    local AllCDMSpellNameToID = {}
    local BuffCDMSpellIDs = {}

    for _, cat in ipairs(categories) do
        if cat.id then
            -- Pass 'true' as the 2nd argument (allowUnlearned) to include unlearned spells too
            local cooldownIDs = C_CooldownViewer.GetCooldownViewerCategorySet(cat.id, true)

            if cooldownIDs and #cooldownIDs > 0 then
                print(string.format("|cff00ff00=== %s (%d) ===|r", cat.name, #cooldownIDs))

                for _, cooldownID in ipairs(cooldownIDs) do
                    local info = C_CooldownViewer.GetCooldownViewerCooldownInfo(cooldownID)
                    if info then
                        -- Resolve active override spell if talented/transformed, otherwise base spellID
                        local displaySpellID = info.overrideSpellID or info.spellID
                        local spellName = displaySpellID and C_Spell.GetSpellName(displaySpellID) or "Unknown / Item Slot"
                        local status = info.isKnown and "|cff88ff88Known|r" or "|cff888888Unlearned|r"

                        if displaySpellID then
                            AllCDMSpellIDs[displaySpellID] = true
                            if cat.id == 2 or cat.id == 3 then -- TrackedBuff and TrackedBars
                                BuffCDMSpellIDs[displaySpellID] = true
                            end
                        end

                        if spellName then
                            AllCDMSpellNameToID[spellName] = displaySpellID
                        end

                        --[[
                        print(string.format(
                            "  [%s] %s (SpellID: %s, CooldownID: %d)",
                            status,
                            spellName,
                            tostring(displaySpellID or "N/A"),
                            cooldownID
                        ))
                        ]]
                    end
                end
            end
        end
    end

    local usedOpts = {}

    for id in pairs(AllCDMSpellIDs) do
        if spells[id] then
            print("|cff88ff88Found|r", C_Spell.GetSpellName(id), id)
            local opts = spells[id]
            usedOpts[opts] = true
        end
    end

    for id, opts in pairs(spells) do
        if not AllCDMSpellIDs[id] and not usedOpts[opts] then
            local oldIDSpellName = C_Spell.GetSpellName(id)
            if oldIDSpellName then
                print(id, oldIDSpellName, "|cffffff88Unused|r", "  NEW:", AllCDMSpellNameToID[oldIDSpellName])
            else
                print(id, oldIDSpellName, "|cffff8888Missing|r", "  was:", opts.name)
            end
        end
    end

    print("=== Missing Buffs from CDM ===")
    for id in pairs(BuffCDMSpellIDs) do
        if not spells[id] then
            print("|cffff8888NotFound|r", C_Spell.GetSpellName(id), id)
        end
    end
end