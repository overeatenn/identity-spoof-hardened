-- language: Luau, executor environment
-- Identity Spoof — Arena UI (hardened) + work.ink key system
-- original by urluvwasenough | reworked with real token validation

getgenv().SpoofConfig = getgenv().SpoofConfig or {
    VictimId = 22375699,
    HelperName = "",
    Premium = true,
    Verified = false,
    SelectedAssets = {},
}

-- ─────────────────────────────────────────
-- KEY SYSTEM (work.ink real validation)
-- 1. Create a link in work.ink dashboard with destination https://work.ink/token
-- 2. Put that short link below as KEY_LINK
-- 3. Users visit KEY_LINK → generate token → paste it here
-- Validation uses public endpoint: https://work.ink/_api/v2/token/isValid/{TOKEN}
-- ─────────────────────────────────────────
local KEY_LINK     = "https://work.ink/YOUR_LINK_HERE"   -- << replace with your work.ink short link
local KEY_STORAGE  = "SpoofKey_v2"                       -- getgenv session unlock
local ONE_TIME_KEY = false                              -- set true to call isValid with ?deleteToken=1

local Config = getgenv().SpoofConfig
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")

repeat task.wait() until game:IsLoaded() and Players.LocalPlayer
local LocalPlayer = Players.LocalPlayer

local SpoofedPlayer = LocalPlayer
local RealName, RealUserId, RealDisplayName
local TargetData, TargetAssets, CurrentCharacter, CharConn = nil, {}, nil, nil
local UIVisible = true
local EquippedLimiteds = {}
local MainUI

local C = {
    bg     = Color3.fromRGB(12, 12, 14),
    panel  = Color3.fromRGB(18, 18, 22),
    row    = Color3.fromRGB(24, 24, 28),
    input  = Color3.fromRGB(16, 16, 20),
    accent = Color3.fromRGB(90, 120, 220),
    on     = Color3.fromRGB(70, 180, 90),
    off    = Color3.fromRGB(55, 55, 62),
    red    = Color3.fromRGB(190, 55, 55),
    text   = Color3.fromRGB(235, 235, 240),
    muted  = Color3.fromRGB(140, 140, 150),
    stroke = Color3.fromRGB(40, 40, 48),
}

local function httpGet(url)
    local ok, res = pcall(game.HttpGet, game, url, true)
    return ok and res or nil
end

local function validateToken(token)
    if not token or token == "" then
        return false, "empty token"
    end
    local url = "https://work.ink/_api/v2/token/isValid/" .. token
    if ONE_TIME_KEY then
        url = url .. "?deleteToken=1"
    end
    local raw = httpGet(url)
    if not raw then
        return false, "request failed"
    end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
    if not ok or type(data) ~= "table" then
        return false, "bad response"
    end
    if data.valid == true then
        return true, data
    end
    return false, "invalid or expired"
end

local function getUserData(userId)
    local raw = httpGet("https://users.roblox.com/v1/users/" .. tostring(userId))
    if not raw then return nil end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
    return ok and data or nil
end

local function resolveUsername(name)
    local body = HttpService:JSONEncode({usernames = {name}, excludeBannedUsers = true})
    local ok, res = pcall(function()
        return game:HttpPost("https://users.roblox.com/v1/usernames/users", body, true, "application/json")
    end)
    if ok and res then
        local dOk, data = pcall(HttpService.JSONDecode, HttpService, res)
        if dOk and data and data.data and data.data[1] then
            return data.data[1].id
        end
    end
    return nil
end

local function getAvatarAssets(userId)
    local raw = httpGet("https://avatar.roblox.com/v1/users/" .. tostring(userId) .. "/avatar")
    if not raw then return {} end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, raw)
    if not ok or type(data) ~= "table" or not data.assets then return {} end
    return data.assets
end

local function clearAppearance(character)
    if not character then return end
    for _, v in ipairs(character:GetChildren()) do
        if v:IsA("Accessory") or v:IsA("Shirt") or v:IsA("Pants") or v:IsA("BodyColors")
            or v:IsA("CharacterMesh") or v:IsA("ShirtGraphic") or v:IsA("Clothing") then
            v:Destroy()
        end
    end
    for _, part in ipairs(character:GetDescendants()) do
        if part:IsA("WrapLayer") or part:IsA("WrapTarget") or part:IsA("SurfaceAppearance") then
            pcall(function() part:Destroy() end)
        end
    end
    local head = character:FindFirstChild("Head")
    if head then
        for _, d in ipairs(head:GetDescendants()) do
            if d:IsA("Decal") or d:IsA("Texture") or d:IsA("SpecialMesh") then
                d:Destroy()
            end
        end
        head.Transparency = 0
        local mesh = Instance.new("SpecialMesh")
        mesh.Name = "Mesh"
        mesh.MeshType = Enum.MeshType.Head
        mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
        mesh.Parent = head
    end
end

local function forceRefresh(character)
    if not character then return end
    local parent = character.Parent
    character.Parent = nil
    task.wait()
    character.Parent = parent
end

local function applySelectedAppearance(character)
    if not character or not TargetData then return end
    local humanoid = character:FindFirstChildOfClass("Humanoid")
    if not humanoid then return end
    clearAppearance(character)

    for _, asset in ipairs(TargetAssets) do
        if Config.SelectedAssets[asset.id] ~= false then
            pcall(function()
                local objs = game:GetObjects("rbxassetid://" .. tostring(asset.id))
                for _, obj in ipairs(objs) do
                    if obj:IsA("Accessory") then
                        humanoid:AddAccessory(obj)
                    elseif obj:IsA("Shirt") or obj:IsA("Pants") or obj:IsA("BodyColors")
                        or obj:IsA("CharacterMesh") or obj:IsA("ShirtGraphic") then
                        obj.Parent = character
                    end
                end
            end)
        end
    end

    local head = character:FindFirstChild("Head")
    if not head then return end

    local faceId, hasDynamicHead, isHeadless = nil, false, false
    for _, asset in ipairs(TargetAssets) do
        local at = asset.assetType and asset.assetType.id
        local name = (asset.name or ""):lower()
        if at == 18 or name:find("face") then faceId = asset.id end
        if at == 79 then hasDynamicHead = true end
        if name:find("headless") then isHeadless = true end
    end

    for _, d in ipairs(head:GetChildren()) do
        if d:IsA("Decal") and (d.Name == "face" or d.Name == "Face") then
            d:Destroy()
        end
    end

    local faceTexture = nil
    if faceId and Config.SelectedAssets[faceId] ~= false then
        pcall(function()
            local objs = game:GetObjects("rbxassetid://" .. tostring(faceId))
            for _, obj in ipairs(objs) do
                if obj:IsA("Decal") then
                    faceTexture = obj.Texture
                    break
                end
                for _, child in ipairs(obj:GetDescendants()) do
                    if child:IsA("Decal") then
                        faceTexture = child.Texture
                        break
                    end
                end
                if faceTexture then break end
            end
        end)
        if not faceTexture then
            local content = httpGet("https://assetdelivery.roblox.com/v1/asset/?id=" .. tostring(faceId))
            if content then
                local imageId = content:match("%?id=(%d+)") or content:match("rbxassetid://(%d+)")
                if imageId then faceTexture = "rbxassetid://" .. imageId end
            end
        end
        if not faceTexture then faceTexture = "rbxassetid://" .. tostring(faceId) end
    end

    if isHeadless or (not faceId and not hasDynamicHead) then
        head.Transparency = 1
        local mesh = head:FindFirstChildOfClass("SpecialMesh")
        if mesh then mesh.Scale = Vector3.new(0, 0, 0) end
    else
        head.Transparency = 0
        local mesh = head:FindFirstChildOfClass("SpecialMesh")
        if not mesh then
            mesh = Instance.new("SpecialMesh")
            mesh.Name = "Mesh"
            mesh.MeshType = Enum.MeshType.Head
            mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
            mesh.Parent = head
        else
            mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
        end
        if faceTexture then
            local face = Instance.new("Decal")
            face.Name = "face"
            face.Face = Enum.NormalId.Front
            face.Texture = faceTexture
            face.Parent = head
        end
    end
    forceRefresh(character)
end

local function onCharacter(character)
    CurrentCharacter = character
    character:WaitForChild("Humanoid", 5)
    if TargetData then
        character.Name = TargetData.name
        local hum = character:FindFirstChildOfClass("Humanoid")
        if hum then hum.DisplayName = TargetData.displayName end
        task.wait(0.35)
        applySelectedAppearance(character)
    end
end

local function applyIdentity()
    if not TargetData then return end
    RealName = SpoofedPlayer.Name
    RealUserId = SpoofedPlayer.UserId
    RealDisplayName = SpoofedPlayer.DisplayName
    SpoofedPlayer.Name = TargetData.name
    SpoofedPlayer.UserId = TargetData.id
    SpoofedPlayer.CharacterAppearanceId = TargetData.id
    SpoofedPlayer.DisplayName = TargetData.displayName
    if SpoofedPlayer.Character then onCharacter(SpoofedPlayer.Character) end
end

pcall(function()
    local oldIndex
    oldIndex = hookmetamethod(game, "__index", newcclosure(function(self, key)
        if checkcaller() then return oldIndex(self, key) end
        if self == SpoofedPlayer then
            if key == "MembershipType" and Config.Premium then
                return Enum.MembershipType.Premium
            end
            if (key == "HasVerifiedBadge" or key == "IsVerified") and Config.Verified then
                return true
            end
        end
        return oldIndex(self, key)
    end))
end)

local function destroyOld()
    pcall(function()
        local old = CoreGui:FindFirstChild("SpoofMarketplace")
        if old then old:Destroy() end
        local oldKey = CoreGui:FindFirstChild("SpoofKeyGate")
        if oldKey then oldKey:Destroy() end
    end)
end
destroyOld()

local function createKeyGate(onSuccess)
    local KeyGui = Instance.new("ScreenGui")
    KeyGui.Name = "SpoofKeyGate"
    KeyGui.ResetOnSpawn = false
    KeyGui.IgnoreGuiInset = true
    KeyGui.DisplayOrder = 1000
    pcall(function() KeyGui.Parent = CoreGui end)
    if not KeyGui.Parent then KeyGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

    local Frame = Instance.new("Frame")
    Frame.Size = UDim2.new(0, 340, 0, 280)
    Frame.Position = UDim2.new(0.5, -170, 0.5, -140)
    Frame.BackgroundColor3 = C.bg
    Frame.BorderSizePixel = 0
    Frame.Parent = KeyGui
    Instance.new("UICorner", Frame).CornerRadius = UDim.new(0, 10)

    local stroke = Instance.new("UIStroke")
    stroke.Color = C.stroke
    stroke.Thickness = 1
    stroke.Parent = Frame

    local Title = Instance.new("TextLabel")
    Title.Size = UDim2.new(1, -20, 0, 28)
    Title.Position = UDim2.new(0, 10, 0, 12)
    Title.BackgroundTransparency = 1
    Title.Text = "KEY REQUIRED"
    Title.TextColor3 = C.text
    Title.Font = Enum.Font.GothamBold
    Title.TextSize = 14
    Title.TextXAlignment = Enum.TextXAlignment.Left
    Title.Parent = Frame

    local Sub = Instance.new("TextLabel")
    Sub.Size = UDim2.new(1, -20, 0, 36)
    Sub.Position = UDim2.new(0, 10, 0, 42)
    Sub.BackgroundTransparency = 1
    Sub.Text = "Visit the link, generate a key,\nthen paste the token below."
    Sub.TextColor3 = C.muted
    Sub.Font = Enum.Font.Gotham
    Sub.TextSize = 11
    Sub.TextXAlignment = Enum.TextXAlignment.Left
    Sub.TextYAlignment = Enum.TextYAlignment.Top
    Sub.Parent = Frame

    local LinkBox = Instance.new("TextBox")
    LinkBox.Size = UDim2.new(1, -20, 0, 28)
    LinkBox.Position = UDim2.new(0, 10, 0, 86)
    LinkBox.BackgroundColor3 = C.input
    LinkBox.BorderSizePixel = 0
    LinkBox.Text = KEY_LINK
    LinkBox.TextColor3 = C.accent
    LinkBox.Font = Enum.Font.Gotham
    LinkBox.TextSize = 11
    LinkBox.ClearTextOnFocus = false
    LinkBox.TextEditable = false
    LinkBox.Parent = Frame
    Instance.new("UICorner", LinkBox).CornerRadius = UDim.new(0, 5)

    local KeyInput = Instance.new("TextBox")
    KeyInput.Size = UDim2.new(1, -20, 0, 32)
    KeyInput.Position = UDim2.new(0, 10, 0, 126)
    KeyInput.BackgroundColor3 = C.input
    KeyInput.BorderSizePixel = 0
    KeyInput.PlaceholderText = "paste token here"
    KeyInput.Text = ""
    KeyInput.TextColor3 = C.text
    KeyInput.Font = Enum.Font.Gotham
    KeyInput.TextSize = 13
    KeyInput.ClearTextOnFocus = false
    KeyInput.Parent = Frame
    Instance.new("UICorner", KeyInput).CornerRadius = UDim.new(0, 5)

    local Status = Instance.new("TextLabel")
    Status.Size = UDim2.new(1, -20, 0, 18)
    Status.Position = UDim2.new(0, 10, 0, 166)
    Status.BackgroundTransparency = 1
    Status.Text = ""
    Status.TextColor3 = C.red
    Status.Font = Enum.Font.Gotham
    Status.TextSize = 11
    Status.TextXAlignment = Enum.TextXAlignment.Left
    Status.Parent = Frame

    local Submit = Instance.new("TextButton")
    Submit.Size = UDim2.new(1, -20, 0, 34)
    Submit.Position = UDim2.new(0, 10, 0, 196)
    Submit.BackgroundColor3 = C.accent
    Submit.BorderSizePixel = 0
    Submit.Text = "UNLOCK"
    Submit.TextColor3 = C.text
    Submit.Font = Enum.Font.GothamBold
    Submit.TextSize = 13
    Submit.Parent = Frame
    Instance.new("UICorner", Submit).CornerRadius = UDim.new(0, 6)

    local function tryUnlock()
        local entered = KeyInput.Text:gsub("%s+", "")
        if entered == "" then
            Status.Text = "enter a token"
            Status.TextColor3 = C.red
            return
        end
        Status.Text = "validating..."
        Status.TextColor3 = C.muted
        task.spawn(function()
            local valid, info = validateToken(entered)
            if valid then
                getgenv()[KEY_STORAGE] = entered
                Status.Text = "unlocked"
                Status.TextColor3 = C.on
                task.wait(0.45)
                KeyGui:Destroy()
                onSuccess()
            else
                Status.Text = tostring(info) or "invalid token"
                Status.TextColor3 = C.red
            end
        end)
    end

    Submit.MouseButton1Click:Connect(tryUnlock)
    KeyInput.FocusLost:Connect(function(enter)
        if enter then tryUnlock() end
    end)
end

local function buildMainUI()
    local ScreenGui = Instance.new("ScreenGui")
    ScreenGui.Name = "SpoofMarketplace"
    ScreenGui.ResetOnSpawn = false
    ScreenGui.IgnoreGuiInset = true
    ScreenGui.DisplayOrder = 999
    pcall(function() ScreenGui.Parent = CoreGui end)
    if not ScreenGui.Parent then ScreenGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end
    MainUI = ScreenGui

    local Main = Instance.new("Frame")
    Main.Size = UDim2.new(0, 380, 0, 540)
    Main.Position = UDim2.new(1, -400, 0.5, -270)
    Main.BackgroundColor3 = C.bg
    Main.BorderSizePixel = 0
    Main.ClipsDescendants = true
    Main.Visible = true
    Main.Parent = ScreenGui
    Instance.new("UICorner", Main).CornerRadius = UDim.new(0, 10)

    local stroke = Instance.new("UIStroke")
    stroke.Color = C.stroke
    stroke.Thickness = 1
    stroke.Parent = Main

    local Header = Instance.new("Frame")
    Header.Size = UDim2.new(1, 0, 0, 44)
    Header.BackgroundColor3 = C.panel
    Header.BorderSizePixel = 0
    Header.Parent = Main

    local Title = Instance.new("TextLabel")
    Title.Size = UDim2.new(1, -40, 1, 0)
    Title.Position = UDim2.new(0, 14, 0, 0)
    Title.BackgroundTransparency = 1
    Title.Text = "IDENTITY SPOOF  ·  hardened"
    Title.TextColor3 = C.text
    Title.Font = Enum.Font.GothamBold
    Title.TextSize = 12
    Title.TextXAlignment = Enum.TextXAlignment.Left
    Title.Parent = Header

    local CloseBtn = Instance.new("TextButton")
    CloseBtn.Size = UDim2.new(0, 36, 0, 36)
    CloseBtn.Position = UDim2.new(1, -38, 0, 4)
    CloseBtn.BackgroundTransparency = 1
    CloseBtn.Text = "×"
    CloseBtn.TextColor3 = C.muted
    CloseBtn.Font = Enum.Font.GothamBold
    CloseBtn.TextSize = 20
    CloseBtn.Parent = Header

    local dragging, dragStart, startPos
    Header.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then
            dragging = true
            dragStart = i.Position
            startPos = Main.Position
        end
    end)
    Header.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
    end)
    UserInputService.InputChanged:Connect(function(i)
        if dragging and i.UserInputType == Enum.UserInputType.MouseMovement then
            local d = i.Position - dragStart
            Main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)

    local TabBar = Instance.new("Frame")
    TabBar.Size = UDim2.new(1, -20, 0, 32)
    TabBar.Position = UDim2.new(0, 10, 0, 52)
    TabBar.BackgroundColor3 = C.panel
    TabBar.BorderSizePixel = 0
    TabBar.Parent = Main
    Instance.new("UICorner", TabBar).CornerRadius = UDim.new(0, 6)

    local function makeTab(text, xScale, tabs)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(1 / tabs, -2, 1, -4)
        b.Position = UDim2.new(xScale, 2, 0, 2)
        b.BackgroundColor3 = Color3.fromRGB(0,0,0)
        b.BackgroundTransparency = 1
        b.BorderSizePixel = 0
        b.Text = text
        b.TextColor3 = C.muted
        b.Font = Enum.Font.GothamBold
        b.TextSize = 10
        b.Parent = TabBar
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
        return b
    end

    local SpoofTab = makeTab("SPOOF", 0, 2)
    local LimitedsTab = makeTab("LIMITEDS", 0.5, 2)
    SpoofTab.BackgroundColor3 = C.accent
    SpoofTab.BackgroundTransparency = 0
    SpoofTab.TextColor3 = C.text

    local SpoofPage = Instance.new("Frame")
    SpoofPage.Size = UDim2.new(1, -20, 0, 440)
    SpoofPage.Position = UDim2.new(0, 10, 0, 92)
    SpoofPage.BackgroundTransparency = 1
    SpoofPage.Parent = Main

    local LimitedsPage = Instance.new("Frame")
    LimitedsPage.Size = UDim2.new(1, -20, 0, 440)
    LimitedsPage.Position = UDim2.new(0, 10, 0, 92)
    LimitedsPage.BackgroundTransparency = 1
    LimitedsPage.Visible = false
    LimitedsPage.Parent = Main

    local function addInput(parent, y, label, placeholder, default)
        local lab = Instance.new("TextLabel")
        lab.Size = UDim2.new(1, 0, 0, 14)
        lab.Position = UDim2.new(0, 0, 0, y)
        lab.BackgroundTransparency = 1
        lab.Text = label
        lab.TextColor3 = C.muted
        lab.Font = Enum.Font.Gotham
        lab.TextSize = 10
        lab.TextXAlignment = Enum.TextXAlignment.Left
        lab.Parent = parent

        local box = Instance.new("TextBox")
        box.Size = UDim2.new(1, 0, 0, 30)
        box.Position = UDim2.new(0, 0, 0, y + 16)
        box.BackgroundColor3 = C.input
        box.BorderSizePixel = 0
        box.Text = default or ""
        box.PlaceholderText = placeholder
        box.TextColor3 = C.text
        box.Font = Enum.Font.Gotham
        box.TextSize = 12
        box.ClearTextOnFocus = false
        box.Parent = parent
        Instance.new("UICorner", box).CornerRadius = UDim.new(0, 5)
        return box
    end

    local IdBox = addInput(SpoofPage, 0, "USER ID / USERNAME", "id or name", tostring(Config.VictimId))
    local HelperBox = addInput(SpoofPage, 56, "HELPER (empty = you)", "player name", Config.HelperName)

    local function makePill(parent, x, y, text, on)
        local b = Instance.new("TextButton")
        b.Size = UDim2.new(0, 90, 0, 28)
        b.Position = UDim2.new(0, x, 0, y)
        b.BackgroundColor3 = on and C.on or C.off
        b.BorderSizePixel = 0
        b.Text = text
        b.TextColor3 = C.text
        b.Font = Enum.Font.Gotham
        b.TextSize = 11
        b.Parent = parent
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 5)
        return b
    end

    local PremBtn = makePill(SpoofPage, 0, 120, "PREMIUM", Config.Premium)
    local VerBtn = makePill(SpoofPage, 98, 120, "VERIFIED", Config.Verified)
    local ApplyBtn = makePill(SpoofPage, 196, 120, "APPLY", true)
    ApplyBtn.BackgroundColor3 = C.accent
    ApplyBtn.Size = UDim2.new(0, 144, 0, 28)

    local statePrem, stateVer = Config.Premium, Config.Verified
    PremBtn.MouseButton1Click:Connect(function()
        statePrem = not statePrem
        Config.Premium = statePrem
        PremBtn.BackgroundColor3 = statePrem and C.on or C.off
    end)
    VerBtn.MouseButton1Click:Connect(function()
        stateVer = not stateVer
        Config.Verified = stateVer
        VerBtn.BackgroundColor3 = stateVer and C.on or C.off
    end)

    local MarketLab = Instance.new("TextLabel")
    MarketLab.Size = UDim2.new(1, 0, 0, 14)
    MarketLab.Position = UDim2.new(0, 0, 0, 162)
    MarketLab.BackgroundTransparency = 1
    MarketLab.Text = "ASSETS"
    MarketLab.TextColor3 = C.muted
    MarketLab.Font = Enum.Font.Gotham
    MarketLab.TextSize = 10
    MarketLab.TextXAlignment = Enum.TextXAlignment.Left
    MarketLab.Parent = SpoofPage

    local Scroller = Instance.new("ScrollingFrame")
    Scroller.Size = UDim2.new(1, 0, 0, 210)
    Scroller.Position = UDim2.new(0, 0, 0, 180)
    Scroller.BackgroundColor3 = C.panel
    Scroller.BorderSizePixel = 0
    Scroller.ScrollBarThickness = 2
    Scroller.ScrollBarImageColor3 = C.stroke
    Scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
    Scroller.Parent = SpoofPage
    Instance.new("UICorner", Scroller).CornerRadius = UDim.new(0, 6)

    local ListLayout = Instance.new("UIListLayout")
    ListLayout.Padding = UDim.new(0, 3)
    ListLayout.Parent = Scroller

    local Status = Instance.new("TextLabel")
    Status.Size = UDim2.new(1, 0, 0, 20)
    Status.Position = UDim2.new(0, 0, 1, -24)
    Status.BackgroundTransparency = 1
    Status.Text = "ready"
    Status.TextColor3 = C.muted
    Status.Font = Enum.Font.Gotham
    Status.TextSize = 11
    Status.TextXAlignment = Enum.TextXAlignment.Left
    Status.Parent = SpoofPage

    local ReapplyBtn = makePill(SpoofPage, 0, 402, "RE-APPLY", false)
    ReapplyBtn.BackgroundColor3 = C.off
    local ClearBtn = makePill(SpoofPage, 98, 402, "STRIP", false)
    ClearBtn.BackgroundColor3 = C.red

    local function equipLimited(assetId, name)
        local char = CurrentCharacter or LocalPlayer.Character
        if not char then
            Status.Text = "no character"
            return false
        end
        local hum = char:FindFirstChildOfClass("Humanoid")
        if not hum then
            Status.Text = "no humanoid"
            return false
        end

        if EquippedLimiteds[assetId] then
            for _, acc in ipairs(char:GetChildren()) do
                if acc:IsA("Accessory") and (acc:GetAttribute("LimitedId") == assetId or acc.Name == EquippedLimiteds[assetId]) then
                    acc:Destroy()
                end
            end
            EquippedLimiteds[assetId] = nil
            return false
        end

        local loaded = false
        pcall(function()
            local objs = game:GetObjects("rbxassetid://" .. tostring(assetId))
            for _, obj in ipairs(objs) do
                if obj:IsA("Accessory") then
                    obj:SetAttribute("LimitedId", assetId)
                    obj.Name = name or obj.Name
                    hum:AddAccessory(obj)
                    EquippedLimiteds[assetId] = obj.Name
                    loaded = true
                elseif obj:IsA("Model") then
                    for _, child in ipairs(obj:GetChildren()) do
                        if child:IsA("Accessory") then
                            child:SetAttribute("LimitedId", assetId)
                            child.Name = name or child.Name
                            hum:AddAccessory(child)
                            EquippedLimiteds[assetId] = child.Name
                            loaded = true
                        end
                    end
                end
            end
        end)

        if not loaded then
            Status.Text = "failed load " .. tostring(assetId)
            return false
        end
        forceRefresh(char)
        return true
    end

    local function buildItemList(parentScroll, layout, entries)
        for _, c in ipairs(parentScroll:GetChildren()) do
            if c:IsA("Frame") then c:Destroy() end
        end
        for _, entry in ipairs(entries) do
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, 0, 0, 34)
            row.BackgroundColor3 = C.row
            row.BorderSizePixel = 0
            row.Parent = parentScroll
            Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)

            local n = Instance.new("TextLabel")
            n.Size = UDim2.new(1, -90, 1, 0)
            n.Position = UDim2.new(0, 10, 0, 0)
            n.BackgroundTransparency = 1
            n.Text = entry.name
            n.TextColor3 = C.text
            n.Font = Enum.Font.Gotham
            n.TextSize = 11
            n.TextXAlignment = Enum.TextXAlignment.Left
            n.TextTruncate = Enum.TextTruncate.AtEnd
            n.Parent = row

            local b = Instance.new("TextButton")
            b.Size = UDim2.new(0, 72, 0, 24)
            b.Position = UDim2.new(1, -80, 0.5, -12)
            b.BackgroundColor3 = C.on
            b.BorderSizePixel = 0
            b.Text = "EQUIP"
            b.TextColor3 = C.text
            b.Font = Enum.Font.GothamBold
            b.TextSize = 10
            b.Parent = row
            Instance.new("UICorner", b).CornerRadius = UDim.new(0, 4)

            b.MouseButton1Click:Connect(function()
                equipLimited(entry.id, entry.name)
                if EquippedLimiteds[entry.id] then
                    b.Text = "UNEQUIP"
                    b.BackgroundColor3 = C.red
                    Status.Text = "equipped " .. entry.name
                else
                    b.Text = "EQUIP"
                    b.BackgroundColor3 = C.on
                    if not Status.Text:find("failed") then
                        Status.Text = "unequipped " .. entry.name
                    end
                end
            end)
        end
        parentScroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 4)
        layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
            parentScroll.CanvasSize = UDim2.new(0, 0, 0, layout.AbsoluteContentSize.Y + 4)
        end)
    end

    local LimLab = Instance.new("TextLabel")
    LimLab.Size = UDim2.new(1, 0, 0, 14)
    LimLab.BackgroundTransparency = 1
    LimLab.Text = "LIMITEDS (verified IDs)"
    LimLab.TextColor3 = C.muted
    LimLab.Font = Enum.Font.Gotham
    LimLab.TextSize = 10
    LimLab.TextXAlignment = Enum.TextXAlignment.Left
    LimLab.Parent = LimitedsPage

    local LimScroll = Instance.new("ScrollingFrame")
    LimScroll.Size = UDim2.new(1, 0, 1, -20)
    LimScroll.Position = UDim2.new(0, 0, 0, 18)
    LimScroll.BackgroundTransparency = 1
    LimScroll.BorderSizePixel = 0
    LimScroll.ScrollBarThickness = 2
    LimScroll.ScrollBarImageColor3 = C.stroke
    LimScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    LimScroll.Parent = LimitedsPage

    local LimLayout = Instance.new("UIListLayout")
    LimLayout.Padding = UDim.new(0, 3)
    LimLayout.Parent = LimScroll

    local PopularLimiteds = {
        {name = "The Null Star", id = 74457178768653},
        {name = "Ghostly Pumpkin Head", id = 84271337813105},
        {name = "Dowager of the Federation", id = 123100016173083},
        {name = "Shedletsekkar", id = 93762663362787},
        {name = "Stormbreak Horns of the Tempest Skies", id = 76479271580913},
        {name = "Cloudbreaker Horns", id = 72066495117016},
        {name = "Skybound Monarch", id = 113106574457169},
        {name = "Flaming Pink Horned Helmet", id = 17756304457},
        {name = "8-Bit Royal Crown", id = 10159600649},
        {name = "Verdant Crown", id = 13241836994},
        {name = "Black Iron Horns", id = 628771505},
        {name = "Silver King of the Night", id = 439945661},
        {name = "Black Iron King of the Night", id = 439946249},
        {name = "Lord of the Federation", id = 88885069},
        {name = "The Void Star", id = 1125510},
        {name = "Fiery Horns of the Netherworld", id = 215718515},
        {name = "Poisoned Horns of the Toxic Wasteland", id = 1744060292},
        {name = "Frozen Horns of the Frigid Planes", id = 74891470},
        {name = "Dominus Empyreus", id = 21070012},
        {name = "Dominus Frigidus", id = 48545806},
        {name = "Dominus Infernus", id = 31158367},
        {name = "Dominus Astra", id = 16206807},
        {name = "Dominus Aureus", id = 138932314},
        {name = "Dominus Messor", id = 64444871},
        {name = "Dominus Rex", id = 250395631},
        {name = "Valkyrie Helm", id = 1365767},
        {name = "Emerald Valkyrie", id = 118847028},
        {name = "Sparkle Time Valkyrie", id = 1402447985},
        {name = "Blackvalk", id = 124730194},
        {name = "Domino Crown", id = 1031429},
        {name = "Red Domino Crown", id = 8336570},
        {name = "Sparkle Time Fedora", id = 1285307},
        {name = "Purple Sparkle Time Fedora", id = 63043890},
        {name = "Black Sparkle Time Fedora", id = 259423244},
        {name = "Red Sparkle Time Fedora", id = 72082328},
        {name = "Midnight Blue Sparkle Time Fedora", id = 100929994},
        {name = "Pink Sparkle Time Fedora", id = 100929604},
        {name = "Green Sparkle Time Fedora", id = 100929794},
        {name = "White Sparkle Time Fedora", id = 100929839},
        {name = "Perfectly Legitimate Business Hat", id = 19027209},
        {name = "Clockwork's Headphones", id = 1235488},
        {name = "Clockwork's Shades", id = 11748356},
        {name = "Bling $$ Necklace", id = 1286491},
        {name = "Eerie Pumpkin Head", id = 1158038},
        {name = "Rainbow Shaggy", id = 4765720},
        {name = "Shaggy", id = 4765728},
        {name = "Thor's Stormbreaker", id = 2988783812},
    }

    buildItemList(LimScroll, LimLayout, PopularLimiteds)

    local function setTab(tab)
        SpoofTab.BackgroundTransparency = 1
        SpoofTab.TextColor3 = C.muted
        LimitedsTab.BackgroundTransparency = 1
        LimitedsTab.TextColor3 = C.muted
        SpoofPage.Visible = false
        LimitedsPage.Visible = false

        if tab == "spoof" then
            SpoofTab.BackgroundColor3 = C.accent
            SpoofTab.BackgroundTransparency = 0
            SpoofTab.TextColor3 = C.text
            SpoofPage.Visible = true
        else
            LimitedsTab.BackgroundColor3 = C.accent
            LimitedsTab.BackgroundTransparency = 0
            LimitedsTab.TextColor3 = C.text
            LimitedsPage.Visible = true
        end
    end
    SpoofTab.MouseButton1Click:Connect(function() setTab("spoof") end)
    LimitedsTab.MouseButton1Click:Connect(function() setTab("limiteds") end)

    local function rebuildAssetList()
        for _, c in ipairs(Scroller:GetChildren()) do
            if c:IsA("Frame") then c:Destroy() end
        end
        for _, asset in ipairs(TargetAssets) do
            local row = Instance.new("Frame")
            row.Size = UDim2.new(1, -4, 0, 32)
            row.BackgroundColor3 = C.row
            row.BorderSizePixel = 0
            row.Parent = Scroller
            Instance.new("UICorner", row).CornerRadius = UDim.new(0, 5)

            local n = Instance.new("TextLabel")
            n.Size = UDim2.new(1, -70, 1, 0)
            n.Position = UDim2.new(0, 10, 0, 0)
            n.BackgroundTransparency = 1
            n.Text = asset.name or "Asset"
            n.TextColor3 = C.text
            n.Font = Enum.Font.Gotham
            n.TextSize = 11
            n.TextXAlignment = Enum.TextXAlignment.Left
            n.TextTruncate = Enum.TextTruncate.AtEnd
            n.Parent = row

            local t = Instance.new("TextButton")
            t.Size = UDim2.new(0, 52, 0, 22)
            t.Position = UDim2.new(1, -60, 0.5, -11)
            t.BackgroundColor3 = C.on
            t.BorderSizePixel = 0
            t.Text = "ON"
            t.TextColor3 = C.text
            t.Font = Enum.Font.GothamBold
            t.TextSize = 10
            t.Parent = row
            Instance.new("UICorner", t).CornerRadius = UDim.new(0, 4)

            Config.SelectedAssets[asset.id] = true
            t.MouseButton1Click:Connect(function()
                local on = not (Config.SelectedAssets[asset.id] ~= false)
                Config.SelectedAssets[asset.id] = on
                t.Text = on and "ON" or "OFF"
                t.BackgroundColor3 = on and C.on or C.red
                if CurrentCharacter then applySelectedAppearance(CurrentCharacter) end
            end)
        end
        Scroller.CanvasSize = UDim2.new(0, 0, 0, ListLayout.AbsoluteContentSize.Y + 4)
    end
    ListLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        Scroller.CanvasSize = UDim2.new(0, 0, 0, ListLayout.AbsoluteContentSize.Y + 4)
    end)

    ApplyBtn.MouseButton1Click:Connect(function()
        local input = IdBox.Text:gsub("%s+", "")
        if input == "" then
            Status.Text = "enter id or username"
            return
        end
        local id = tonumber(input)
        if not id then
            Status.Text = "resolving..."
            id = resolveUsername(input)
            if not id then
                Status.Text = "username not found"
                return
            end
        end
        Config.VictimId = id
        Config.HelperName = HelperBox.Text:gsub("%s+", "")
        if Config.HelperName ~= "" then
            SpoofedPlayer = Players:FindFirstChild(Config.HelperName)
            if not SpoofedPlayer then
                Status.Text = "helper not found"
                return
            end
        else
            SpoofedPlayer = LocalPlayer
        end
        Status.Text = "fetching..."
        TargetData = getUserData(id)
        if not TargetData then
            Status.Text = "fetch failed"
            return
        end
        TargetAssets = getAvatarAssets(id)
        Config.SelectedAssets = {}
        for _, a in ipairs(TargetAssets) do
            Config.SelectedAssets[a.id] = true
        end
        if CharConn then CharConn:Disconnect() end
        CharConn = SpoofedPlayer.CharacterAdded:Connect(onCharacter)
        applyIdentity()
        rebuildAssetList()
        Status.Text = "spoofed → " .. TargetData.name
    end)

    ReapplyBtn.MouseButton1Click:Connect(function()
        if CurrentCharacter and TargetData then
            applySelectedAppearance(CurrentCharacter)
            Status.Text = "re-applied"
        end
    end)

    ClearBtn.MouseButton1Click:Connect(function()
        if CurrentCharacter then
            clearAppearance(CurrentCharacter)
            forceRefresh(CurrentCharacter)
            EquippedLimiteds = {}
            Status.Text = "stripped"
        end
    end)

    CloseBtn.MouseButton1Click:Connect(function()
        UIVisible = false
        Main.Visible = false
    end)

    UserInputService.InputBegan:Connect(function(input, gp)
        if gp then return end
        if input.KeyCode == Enum.KeyCode.RightControl or input.KeyCode == Enum.KeyCode.Insert then
            UIVisible = not UIVisible
            Main.Visible = UIVisible
        end
    end)

    if SpoofedPlayer.Character then
        CurrentCharacter = SpoofedPlayer.Character
    end

    print("[Identity Spoof] unlocked — RightControl / Insert")
end

-- ENTRY
if getgenv()[KEY_STORAGE] then
    -- already unlocked this session, re-validate quickly
    local stillValid = validateToken(getgenv()[KEY_STORAGE])
    if stillValid then
        buildMainUI()
    else
        getgenv()[KEY_STORAGE] = nil
        createKeyGate(buildMainUI)
    end
else
    createKeyGate(buildMainUI)
end
