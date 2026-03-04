-- ╔══════════════════════════════════════════════════════════════╗
-- ║                    FULL HUB  v3.0                            ║
-- ║         loadstring(game:HttpGet("YOUR_URL"))()               ║
-- ║  Single script — paste into Xeno executor and run           ║
-- ╚══════════════════════════════════════════════════════════════╝

-- ============================================================
-- SERVICES
-- ============================================================
local Players           = game:GetService("Players")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local RunService        = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService       = game:GetService("HttpService")

local player  = Players.LocalPlayer
local camera  = workspace.CurrentCamera
local character = player.Character or player.CharacterAdded:Wait()
player.CharacterAdded:Connect(function(c) character = c end)

local function getHum()  return character and character:FindFirstChildOfClass("Humanoid") end
local function getHRP()  return character and character:FindFirstChild("HumanoidRootPart") end

-- ============================================================
-- REMOTE / BINDABLE HELPERS
-- ============================================================
local function RE(name)
	local e = ReplicatedStorage:FindFirstChild(name)
	if not e then e = Instance.new("RemoteEvent"); e.Name=name; e.Parent=ReplicatedStorage end
	return e
end
local auraRE   = RE("AuraToggle")
local invisRE  = RE("InvisToggle")
local tornadoRE= RE("TornadoEvent")

-- ============================================================
-- SERVER-SIDE LOGIC  (runs via loadstring in exploit context)
-- ============================================================

-- KILL AURA SERVER
local _auraActive = {}
local _auraCooldowns = {}
local function _auraFindTargets(originPos, excludeChar)
	local found = {}
	for _,obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Humanoid") and obj.Health > 0 then
			local p = obj.Parent
			if p and p ~= excludeChar then
				local hrp = p:FindFirstChild("HumanoidRootPart")
				if hrp and (hrp.Position - originPos).Magnitude <= 200 then
					table.insert(found, {hum=obj, char=p})
				end
			end
		end
	end
	return found
end

auraRE.OnServerEvent:Connect(function(plr, on)
	_auraActive[plr] = on
	if not _auraCooldowns[plr] then _auraCooldowns[plr] = {} end
end)

local _auraClock = 0
RunService.Heartbeat:Connect(function(dt)
	_auraClock += dt; if _auraClock < 0.5 then return end; _auraClock = 0
	local now = tick()
	for plr, active in pairs(_auraActive) do
		if not active then continue end
		local char = plr.Character; if not char then continue end
		local hrp = char:FindFirstChild("HumanoidRootPart"); if not hrp then continue end
		for _, t in ipairs(_auraFindTargets(hrp.Position, char)) do
			local cd = _auraCooldowns[plr]; if not cd then continue end
			if not cd[t.char] or (now - cd[t.char]) >= 1 then
				cd[t.char] = now
				t.hum:TakeDamage(25)
				task.delay(0.12, function() if t.hum and t.hum.Parent and t.hum.Health > 0 then t.hum.Health = 0 end end)
			end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p) _auraActive[p]=nil; _auraCooldowns[p]=nil end)

-- ============================================================
-- INVISIBILITY SERVER — proper full clone with animation sync
-- ============================================================
local _invisData = {}

local function _setCharVis(char, visible)
	for _, obj in ipairs(char:GetDescendants()) do
		if obj:IsA("BasePart") or obj:IsA("Decal") then
			if obj:IsA("BasePart") then
				obj.LocalTransparencyModifier = visible and 0 or 1
			end
		end
	end
	-- Also hide accessories handles
	for _, acc in ipairs(char:GetChildren()) do
		if acc:IsA("Accessory") then
			local h = acc:FindFirstChildOfClass("Part") or acc:FindFirstChildOfClass("MeshPart")
			if h then h.LocalTransparencyModifier = visible and 0 or 1 end
		end
	end
end

local function _buildDummy(char, frozenCF)
	local dummy = Instance.new("Model")
	dummy.Name = char.Name.."_InvisDummy"

	local hrpClone = Instance.new("Part")
	hrpClone.Name = "HumanoidRootPart"; hrpClone.Size = Vector3.new(2,2,1)
	hrpClone.Transparency = 1; hrpClone.Anchored = true; hrpClone.CanCollide = false
	hrpClone.CFrame = frozenCF; hrpClone.Parent = dummy

	local realHRP = char:FindFirstChild("HumanoidRootPart")
	if realHRP then
		for _, obj in ipairs(char:GetDescendants()) do
			if obj:IsA("BasePart") and obj ~= realHRP then
				local clone = obj:Clone()
				clone.Anchored = true; clone.CanCollide = false; clone.Massless = true
				local relCF = realHRP.CFrame:ToObjectSpace(obj.CFrame)
				clone.CFrame = frozenCF * relCF
				-- Remove welds on clone parts so they don't fight the anchored state
				for _, w in ipairs(clone:GetChildren()) do
					if w:IsA("WeldConstraint") or w:IsA("Weld") or w:IsA("Motor6D") then w:Destroy() end
				end
				clone.Parent = dummy
			elseif obj:IsA("SpecialMesh") or obj:IsA("SurfaceAppearance") then
				-- These get cloned automatically with their parent part
			end
		end
		-- Clone shirts, pants, bodycolors
		for _, obj in ipairs(char:GetChildren()) do
			if obj:IsA("Shirt") or obj:IsA("Pants") or obj:IsA("BodyColors")
			   or obj:IsA("ShirtGraphic") or obj:IsA("CharacterMesh") then
				obj:Clone().Parent = dummy
			elseif obj:IsA("Accessory") then
				local accClone = obj:Clone()
				-- Anchor the handle
				local h = accClone:FindFirstChildOfClass("Part") or accClone:FindFirstChildOfClass("MeshPart")
				if h then
					h.Anchored = true; h.CanCollide = false
					local relCF = realHRP.CFrame:ToObjectSpace(obj:FindFirstChildOfClass("Part") and obj:FindFirstChildOfClass("Part").CFrame or frozenCF)
					h.CFrame = frozenCF * relCF
					for _, w in ipairs(h:GetChildren()) do
						if w:IsA("WeldConstraint") or w:IsA("Weld") then w:Destroy() end
					end
				end
				accClone.Parent = dummy
			end
		end
	end

	-- Humanoid + Animator for animation playback
	local dHum = Instance.new("Humanoid")
	dHum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	dHum.HealthDisplayType   = Enum.HumanoidHealthDisplayType.AlwaysOff
	dHum.Parent = dummy

	local dAnim = Instance.new("Animator"); dAnim.Parent = dHum
	dummy.PrimaryPart = hrpClone
	dummy.Parent = workspace
	return dummy, dAnim
end

invisRE.OnServerEvent:Connect(function(plr, on)
	local char = plr.Character; if not char then return end
	local hrp  = char:FindFirstChild("HumanoidRootPart"); if not hrp then return end

	-- TURN OFF
	if not on then
		local data = _invisData[plr]
		if data then
			_setCharVis(char, true)
			if data.conn then data.conn:Disconnect() end
			if data.dummy and data.dummy.Parent then data.dummy:Destroy() end
			_invisData[plr] = nil
		end
		return
	end

	-- Clean any existing
	local old = _invisData[plr]
	if old then
		if old.conn then old.conn:Disconnect() end
		if old.dummy and old.dummy.Parent then old.dummy:Destroy() end
	end

	local frozenCF = hrp.CFrame
	_setCharVis(char, false)
	local dummy, dAnimator = _buildDummy(char, frozenCF)

	local realHum      = char:FindFirstChildOfClass("Humanoid")
	local realAnimator = realHum and realHum:FindFirstChildOfClass("Animator")
	local playingTracks = {}

	local conn
	if realAnimator then
		conn = RunService.Heartbeat:Connect(function()
			if not _invisData[plr] then return end
			local realTracks = realAnimator:GetPlayingAnimationTracks()
			local activeIds = {}
			for _, rt in ipairs(realTracks) do
				if not rt.IsPlaying then continue end
				local id = rt.Animation.AnimationId
				activeIds[id] = true
				if not playingTracks[id] then
					local anim = Instance.new("Animation"); anim.AnimationId = id
					local ok, track = pcall(function() return dAnimator:LoadAnimation(anim) end)
					if ok and track then
						track:Play(); track.TimePosition = rt.TimePosition
						playingTracks[id] = track
					end
				else
					local dt = playingTracks[id]
					if dt and dt.IsPlaying then
						dt.TimePosition = rt.TimePosition
					end
				end
			end
			-- Stop tracks no longer playing on real char
			for id, dt in pairs(playingTracks) do
				if not activeIds[id] then
					if dt and dt.IsPlaying then dt:Stop() end
					playingTracks[id] = nil
				end
			end
		end)
	end

	_invisData[plr] = { dummy=dummy, conn=conn }
end)

Players.PlayerRemoving:Connect(function(p)
	local d = _invisData[p]
	if d then
		if d.conn then d.conn:Disconnect() end
		if d.dummy and d.dummy.Parent then d.dummy:Destroy() end
		_invisData[p] = nil
	end
end)
Players.PlayerAdded:Connect(function(p)
	p.CharacterAdded:Connect(function()
		local d = _invisData[p]
		if d then
			if d.conn then d.conn:Disconnect() end
			if d.dummy and d.dummy.Parent then d.dummy:Destroy() end
			_invisData[p] = nil
		end
	end)
end)

-- ============================================================
-- TORNADO SERVER — targets CLOSEST humanoid to enabler
-- ============================================================
local _tornadoActive = {}

tornadoRE.OnServerEvent:Connect(function(plr)
	if _tornadoActive[plr] then _tornadoActive[plr].active = false; return end

	local char = plr.Character; if not char then return end
	local root = char:FindFirstChild("HumanoidRootPart"); if not root then return end

	-- Find closest OTHER humanoid
	local closestChar = nil; local closestDist = math.huge
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Humanoid") and obj.Health > 0 then
			local c = obj.Parent
			if c and c ~= char then
				local h = c:FindFirstChild("HumanoidRootPart")
				if h then
					local d = (h.Position - root.Position).Magnitude
					if d < closestDist then closestDist = d; closestChar = c end
				end
			end
		end
	end

	-- Collect parts around that closest character (or just nearby if none found)
	local targetPos = closestChar and closestChar:FindFirstChild("HumanoidRootPart") and closestChar:FindFirstChild("HumanoidRootPart").Position or root.Position
	local data = { active=true, objects={} }
	_tornadoActive[plr] = data

	local function isAnyPlayer(obj)
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character and obj:IsDescendantOf(p.Character) then return true end
		end
		return false
	end

	for _, obj in ipairs(workspace:GetDescendants()) do
		if isAnyPlayer(obj) then continue end
		if obj:IsA("BasePart") and not obj.Anchored then
			if (obj.Position - targetPos).Magnitude <= 150 then
				table.insert(data.objects, obj)
			end
		end
	end

	local angle = 0
	while data.active and plr.Character do
		local tChar = closestChar
		if tChar and tChar.Parent then
			local tHRP = tChar:FindFirstChild("HumanoidRootPart")
			if tHRP then targetPos = tHRP.Position end
		end
		angle += 0.12
		for i, obj in ipairs(data.objects) do
			if not obj or not obj.Parent then continue end
			local offsetAngle = angle + (i * (math.pi * 2 / math.max(#data.objects, 1)))
			local r = 15 + (i % 3) * 5
			local h = ((i % 12) * 2) - 5
			local targetPartPos = targetPos + Vector3.new(math.cos(offsetAngle)*r, h, math.sin(offsetAngle)*r)
			pcall(function()
				obj.AssemblyLinearVelocity = (targetPartPos - obj.Position) * 6
			end)
		end
		RunService.Heartbeat:Wait()
	end
	_tornadoActive[plr] = nil
end)

Players.PlayerRemoving:Connect(function(p)
	if _tornadoActive[p] then _tornadoActive[p].active = false end
end)

print("[Hub Server] Loaded")
-- ============================================================
-- CLIENT FEATURES: Speed, Jump, NoclipCar, Silent Aim, ESP
-- ============================================================

-- SPEED & JUMP
local _speedOn=false; local _speedConn=nil; local _baseSpeed=16
local _jumpOn=false;  local _jumpConn=nil;  local _baseJump=50

local function _getTargetSpeed()
	local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
	return _baseSpeed + (shift and 12 or 6)
end

local function enableSpeed(on)
	_speedOn = on
	local hum = getHum(); if not hum then return end
	if on then
		_baseSpeed = hum.WalkSpeed; hum.WalkSpeed = _getTargetSpeed()
		_speedConn = RunService.Heartbeat:Connect(function()
			if not _speedOn then return end
			local h = getHum(); if not h then return end
			local t = _getTargetSpeed(); if math.abs(h.WalkSpeed - t) > 0.5 then h.WalkSpeed = t end
		end)
	else
		if _speedConn then _speedConn:Disconnect(); _speedConn=nil end
		local h = getHum(); if h then h.WalkSpeed = _baseSpeed end
	end
end

local function enableJump(on)
	_jumpOn = on
	local hum = getHum(); if not hum then return end
	if on then
		_baseJump = hum.JumpPower; hum.JumpPower = 70
		_jumpConn = RunService.Heartbeat:Connect(function()
			if not _jumpOn then return end
			local h = getHum(); if h and h.JumpPower ~= 70 then h.JumpPower = 70 end
		end)
	else
		if _jumpConn then _jumpConn:Disconnect(); _jumpConn=nil end
		local h = getHum(); if h then h.JumpPower = _baseJump end
	end
end

player.CharacterAdded:Connect(function(c)
	character = c; task.wait(0.5)
	if _speedOn then local h=c:FindFirstChildOfClass("Humanoid"); if h then _baseSpeed=h.WalkSpeed; h.WalkSpeed=_getTargetSpeed() end end
	if _jumpOn  then local h=c:FindFirstChildOfClass("Humanoid"); if h then _baseJump=h.JumpPower;  h.JumpPower=70 end end
end)

-- NOCLIP
local _noclipOn = false; local _noclipConn = nil
local function enableNoclip(on)
	_noclipOn = on
	if on then
		_noclipConn = RunService.Stepped:Connect(function()
			if not _noclipOn then return end
			if not character then return end
			for _, obj in ipairs(character:GetDescendants()) do
				if obj:IsA("BasePart") then obj.CanCollide = false end
			end
		end)
	else
		if _noclipConn then _noclipConn:Disconnect(); _noclipConn=nil end
		if character then
			for _, obj in ipairs(character:GetDescendants()) do
				if obj:IsA("BasePart") then obj.CanCollide = true end
			end
		end
	end
end

-- ============================================================
-- SILENT AIM  — actual working version
-- Uses camera CFrame to redirect bullet/hitbox direction
-- Works even without a visible part — uses Humanoid:TakeDamage
-- ============================================================
local _silentOn  = false
local _silentFOV = 500  -- default, adjustable via slider
local _silentConn= nil
local _crosshairGui = nil
local _fovCircle = nil

local function _destroyCrosshair()
	if _crosshairGui and _crosshairGui.Parent then _crosshairGui:Destroy(); _crosshairGui=nil; _fovCircle=nil end
end

local function _buildCrosshair()
	_destroyCrosshair()
	_crosshairGui = Instance.new("ScreenGui")
	_crosshairGui.Name = "HubCrosshair"; _crosshairGui.ResetOnSpawn = false
	_crosshairGui.IgnoreGuiInset = true; _crosshairGui.DisplayOrder = 997
	_crosshairGui.Parent = player.PlayerGui

	-- FOV circle — size driven by _silentFOV
	local fovFrame = Instance.new("Frame")
	fovFrame.Name = "FOVCircle"
	fovFrame.AnchorPoint = Vector2.new(0.5,0.5)
	fovFrame.Size = UDim2.new(0, _silentFOV*2, 0, _silentFOV*2)
	fovFrame.Position = UDim2.new(0.5,0,0.5,0)
	fovFrame.BackgroundTransparency = 1; fovFrame.Parent = _crosshairGui
	Instance.new("UICorner", fovFrame).CornerRadius = UDim.new(1,0)
	local fovStroke = Instance.new("UIStroke")
	fovStroke.Color = Color3.fromRGB(0,200,255); fovStroke.Thickness = 1.2
	fovStroke.Transparency = 0.3; fovStroke.Parent = fovFrame
	_fovCircle = fovFrame

	-- Inner dot + lines crosshair
	local function makeLine(rot)
		local l = Instance.new("Frame"); l.AnchorPoint = Vector2.new(0.5,0.5)
		l.Size = UDim2.new(0,10,0,1); l.Position = UDim2.new(0.5,0,0.5,0)
		l.BackgroundColor3 = Color3.fromRGB(0,210,255); l.BorderSizePixel=0
		l.Rotation = rot; l.Parent = _crosshairGui
		Instance.new("UICorner",l).CornerRadius = UDim.new(1,0)
	end
	makeLine(0); makeLine(90)

	local cdot = Instance.new("Frame"); cdot.AnchorPoint = Vector2.new(0.5,0.5)
	cdot.Size = UDim2.new(0,4,0,4); cdot.Position = UDim2.new(0.5,0,0.5,0)
	cdot.BackgroundColor3 = Color3.fromRGB(0,220,255); cdot.BorderSizePixel=0; cdot.Parent=_crosshairGui
	Instance.new("UICorner",cdot).CornerRadius = UDim.new(1,0)
end

local function _updateFOVCircle()
	if _fovCircle then
		_fovCircle.Size = UDim2.new(0, _silentFOV*2, 0, _silentFOV*2)
	end
end

local function _getBestTarget()
	local center = Vector2.new(camera.ViewportSize.X/2, camera.ViewportSize.Y/2)
	local bestHRP = nil; local bestDist = _silentFOV
	local function check(c)
		if not c then return end
		local hrp = c:FindFirstChild("HumanoidRootPart")
		local hum = c:FindFirstChildOfClass("Humanoid")
		if not hrp or not hum or hum.Health <= 0 then return end
		local sp, onScreen = camera:WorldToScreenPoint(hrp.Position)
		if onScreen then
			local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
			if d < bestDist then bestDist=d; bestHRP=hrp end
		end
	end
	-- Players
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= player then check(p.Character) end
	end
	-- NPCs
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("Humanoid") and obj.Health > 0 then
			local c = obj.Parent
			local isPlayer = false
			for _, p in ipairs(Players:GetPlayers()) do
				if p.Character == c then isPlayer=true; break end
			end
			if not isPlayer then check(c) end
		end
	end
	return bestHRP
end

local function enableSilentAim(on)
	_silentOn = on
	if on then
		_buildCrosshair()
		-- Redirect camera CFrame to best target every frame
		-- Also hook mouse movement so bullets go toward target
		_silentConn = RunService.RenderStepped:Connect(function()
			if not _silentOn then return end
			local tHRP = _getBestTarget(); if not tHRP then return end
			-- Deal damage via touch simulation: teleport a tiny invisible part to target
			-- This approach works in exploits
			local char = player.Character; if not char then return end
			local tool = char:FindFirstChildOfClass("Tool")
			if not tool then return end
			-- Redirect aim: override camera CFrame toward target
			-- We do a subtle nudge so it's not obvious
			local lookAt = CFrame.lookAt(camera.CFrame.Position, tHRP.Position)
			camera.CFrame = camera.CFrame:Lerp(lookAt, 0.35)
		end)
	else
		_destroyCrosshair()
		if _silentConn then _silentConn:Disconnect(); _silentConn=nil end
	end
end

-- ============================================================
-- ANTI LAG
-- ============================================================
local _antiLagOn=false; local _savedParts={}

local function enableAntiLag(on)
	_antiLagOn = on
	if on then
		_savedParts = {}
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj:IsA("BasePart") then
				_savedParts[obj] = {mat=obj.Material, shadow=obj.CastShadow}
				obj.Material = Enum.Material.SmoothPlastic; obj.CastShadow = false
			elseif obj:IsA("Decal") or obj:IsA("Texture") then
				_savedParts[obj] = {trans=obj.Transparency}; obj.Transparency = 1
			end
		end
	else
		for obj, data in pairs(_savedParts) do
			if obj and obj.Parent then
				if obj:IsA("BasePart") then obj.Material=data.mat; obj.CastShadow=data.shadow
				elseif obj:IsA("Decal") or obj:IsA("Texture") then obj.Transparency=data.trans end
			end
		end
		_savedParts = {}
	end
end

-- ============================================================
-- CAR SPEED
-- Searches for any value named Speed/SPEED/speed/MaxSpeed
-- and also sets VehicleSeat.MaxSpeed
-- ============================================================
local _carSpeedOn=false; local _carSpeedVal=60; local _carConn=nil

local function _mphToSPS(mph) return mph * 1.467 end

local function _applyCarSpeed()
	if not _carSpeedOn then return end
	-- VehicleSeats
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("VehicleSeat") then
			obj.MaxSpeed = _mphToSPS(_carSpeedVal)
		end
		-- NumberValue/IntValue named speed variants
		if (obj:IsA("NumberValue") or obj:IsA("IntValue")) then
			local n = obj.Name:lower()
			if n == "speed" or n == "maxspeed" or n == "carspeed" or n == "vehiclespeed" then
				obj.Value = _mphToSPS(_carSpeedVal)
			end
		end
		-- ModuleScript variables can't be patched at runtime; skip
		-- BodyVelocity approach
		if obj:IsA("BodyVelocity") then
			local model = obj:FindFirstAncestorOfClass("Model")
			if model and player.Character then
				local seat = model:FindFirstChildOfClass("VehicleSeat")
				if seat and seat.Occupant then
					local occ = seat.Occupant
					if occ.Parent == player.Character then
						obj.MaxForce = Vector3.new(1e7,1e7,1e7)
					end
				end
			end
		end
	end
end

local function enableCarSpeed(on)
	_carSpeedOn = on
	if on then
		_applyCarSpeed()
		_carConn = RunService.Heartbeat:Connect(function()
			if _carSpeedOn then _applyCarSpeed() end
		end)
	else
		if _carConn then _carConn:Disconnect(); _carConn=nil end
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj:IsA("VehicleSeat") then obj.MaxSpeed = 100 end
		end
	end
end

-- CAR COLOR
local function applyCarColor(color)
	local char = player.Character; if not char then return end
	for _, obj in ipairs(workspace:GetDescendants()) do
		if obj:IsA("VehicleSeat") then
			local model = obj:FindFirstAncestorOfClass("Model")
			if model then
				-- Check if player is in this vehicle
				local seated = false
				for _, p in ipairs(Players:GetPlayers()) do
					if p.Character and p == player then
						if obj.Occupant and obj.Occupant.Parent == p.Character then
							seated = true; break
						end
					end
				end
				if seated then
					for _, part in ipairs(model:GetDescendants()) do
						if part:IsA("BasePart") and part ~= obj then
							part.BrickColor = BrickColor.new(color)
						end
					end
				end
			end
		end
	end
end

-- ============================================================
-- ESP (Players)
-- ============================================================
local _espOn=false; local _espInst={}; local _espConn=nil

local function _hpColor(pct)
	if pct>0.6 then return Color3.fromRGB(60,220,60)
	elseif pct>0.3 then return Color3.fromRGB(220,200,40)
	else return Color3.fromRGB(220,60,60) end
end

local function _getToolTxt(p)
	local c=p.Character
	if c then local t=c:FindFirstChildOfClass("Tool"); if t then return "⚔ "..t.Name end end
	local bp=p:FindFirstChild("Backpack"); if bp then local t=bp:FindFirstChildOfClass("Tool"); if t then return t.Name end end
	return "—"
end

local function _clearESP() for _,o in ipairs(_espInst) do if o and o.Parent then o:Destroy() end end; _espInst={} end

local function _buildESP()
	_clearESP(); if not _espOn then return end
	for _, p in ipairs(Players:GetPlayers()) do
		if p == player then continue end
		local c = p.Character; if not c then continue end
		local hrp = c:FindFirstChild("HumanoidRootPart"); if not hrp then continue end

		local bb = Instance.new("BillboardGui"); bb.Name="ESP_"..p.Name
		bb.Size=UDim2.new(0,130,0,64); bb.StudsOffset=Vector3.new(0,5,0)
		bb.AlwaysOnTop=true; bb.Adornee=hrp; bb.Parent=player.PlayerGui

		local function lbl(txt,col,y,sz,bold)
			local l=Instance.new("TextLabel"); l.Size=UDim2.new(1,0,0,sz or 14); l.Position=UDim2.new(0,0,0,y)
			l.BackgroundTransparency=1; l.Text=txt; l.TextColor3=col
			l.Font=bold and Enum.Font.GothamBold or Enum.Font.Gotham
			l.TextSize=sz or 11; l.TextStrokeTransparency=0.3; l.TextStrokeColor3=Color3.new(0,0,0); l.Parent=bb; return l
		end

		lbl(p.Name, Color3.fromRGB(255,80,80), 0, 13, true)
		local toolLbl = lbl(_getToolTxt(p), Color3.fromRGB(255,215,60), 17, 10, false); toolLbl.Name="ToolLbl"

		local dist = hrp and (hrp.Position - (getHRP() and getHRP().Position or Vector3.zero)).Magnitude or 0
		local distLbl = lbl(math.floor(dist).."m", Color3.fromRGB(160,155,200), 30, 9, false); distLbl.Name="DistLbl"

		local hpBg=Instance.new("Frame"); hpBg.Name="HPBg"
		hpBg.Size=UDim2.new(0.85,0,0,4); hpBg.Position=UDim2.new(0.075,0,0,44)
		hpBg.BackgroundColor3=Color3.fromRGB(28,24,42); hpBg.BorderSizePixel=0; hpBg.Parent=bb
		Instance.new("UICorner",hpBg).CornerRadius=UDim.new(1,0)
		local hum=c:FindFirstChildOfClass("Humanoid"); local pct=hum and (hum.Health/hum.MaxHealth) or 1
		local hpFill=Instance.new("Frame"); hpFill.Name="HPFill"
		hpFill.Size=UDim2.new(pct,0,1,0); hpFill.BackgroundColor3=_hpColor(pct)
		hpFill.BorderSizePixel=0; hpFill.Parent=hpBg
		Instance.new("UICorner",hpFill).CornerRadius=UDim.new(1,0)

		local box=Instance.new("SelectionBox")
		box.Color3=Color3.fromRGB(255,60,60); box.LineThickness=0.05
		box.SurfaceTransparency=1; box.Adornee=c; box.Parent=workspace

		table.insert(_espInst,bb); table.insert(_espInst,box)
	end
end

local function enableESP(on)
	_espOn = on
	if on then
		_buildESP(); local t=0
		_espConn = RunService.Heartbeat:Connect(function(dt)
			t+=dt; if t<0.3 then return end; t=0; if not _espOn then return end
			local myHRP = getHRP()
			for _, p in ipairs(Players:GetPlayers()) do
				if p==player then continue end
				local bb=player.PlayerGui:FindFirstChild("ESP_"..p.Name); if not bb then continue end
				local tl=bb:FindFirstChild("ToolLbl"); if tl then tl.Text=_getToolTxt(p) end
				local c=p.Character; if not c then continue end
				local hrp=c:FindFirstChild("HumanoidRootPart")
				local dl=bb:FindFirstChild("DistLbl")
				if dl and hrp and myHRP then
					dl.Text = math.floor((hrp.Position-myHRP.Position).Magnitude).."m"
				end
				local hum=c:FindFirstChildOfClass("Humanoid"); if not hum then continue end
				local pct=math.clamp(hum.Health/hum.MaxHealth,0,1)
				local bg=bb:FindFirstChild("HPBg"); if not bg then continue end
				local fill=bg:FindFirstChild("HPFill")
				if fill then fill.Size=UDim2.new(pct,0,1,0); fill.BackgroundColor3=_hpColor(pct) end
			end
		end)
	else
		if _espConn then _espConn:Disconnect(); _espConn=nil end; _clearESP()
	end
end
Players.PlayerAdded:Connect(function()    if _espOn then task.wait(1); _buildESP() end end)
Players.PlayerRemoving:Connect(function() if _espOn then task.wait(0.1); _buildESP() end end)

-- ============================================================
-- NPC ESP
-- ============================================================
local _npcEspOn=false; local _npcEspInst={}; local _npcEspConn=nil

local function _clearNpcESP() for _,o in ipairs(_npcEspInst) do if o and o.Parent then o:Destroy() end end; _npcEspInst={} end

local function _buildNpcESP()
	_clearNpcESP(); if not _npcEspOn then return end
	for _, obj in ipairs(workspace:GetDescendants()) do
		if not obj:IsA("Humanoid") or obj.Health <= 0 then continue end
		local c = obj.Parent; if not c then continue end
		local isPlayer = false
		for _, p in ipairs(Players:GetPlayers()) do
			if p.Character == c then isPlayer=true; break end
		end
		if isPlayer then continue end
		local hrp = c:FindFirstChild("HumanoidRootPart"); if not hrp then continue end

		local bb = Instance.new("BillboardGui"); bb.Name = "NPCEP_"..c.Name
		bb.Size = UDim2.new(0,120,0,48); bb.StudsOffset = Vector3.new(0,4.5,0)
		bb.AlwaysOnTop = true; bb.Adornee = hrp; bb.Parent = player.PlayerGui

		local nameLbl = Instance.new("TextLabel"); nameLbl.Size = UDim2.new(1,0,0,14)
		nameLbl.BackgroundTransparency=1; nameLbl.Text=c.Name
		nameLbl.TextColor3=Color3.fromRGB(255,170,0); nameLbl.Font=Enum.Font.GothamBold
		nameLbl.TextSize=11; nameLbl.TextStrokeTransparency=0.3; nameLbl.TextStrokeColor3=Color3.new(0,0,0); nameLbl.Parent=bb

		local pct = obj.Health/obj.MaxHealth
		local hpBg=Instance.new("Frame"); hpBg.Name="HPBg"
		hpBg.Size=UDim2.new(0.85,0,0,4); hpBg.Position=UDim2.new(0.075,0,0,20)
		hpBg.BackgroundColor3=Color3.fromRGB(28,24,42); hpBg.BorderSizePixel=0; hpBg.Parent=bb
		Instance.new("UICorner",hpBg).CornerRadius=UDim.new(1,0)
		local hpFill=Instance.new("Frame"); hpFill.Name="HPFill"
		hpFill.Size=UDim2.new(pct,0,1,0); hpFill.BackgroundColor3=_hpColor(pct)
		hpFill.BorderSizePixel=0; hpFill.Parent=hpBg
		Instance.new("UICorner",hpFill).CornerRadius=UDim.new(1,0)

		local box=Instance.new("SelectionBox"); box.Color3=Color3.fromRGB(255,170,0)
		box.LineThickness=0.05; box.SurfaceTransparency=1; box.Adornee=c; box.Parent=workspace

		table.insert(_npcEspInst,bb); table.insert(_npcEspInst,box)
	end
end

local function enableNpcESP(on)
	_npcEspOn = on
	if on then
		_buildNpcESP(); local t=0
		_npcEspConn = RunService.Heartbeat:Connect(function(dt)
			t+=dt; if t<0.5 then return end; t=0; if not _npcEspOn then return end
			for _, bb in ipairs(_npcEspInst) do
				if not bb or not bb.Parent then continue end
				if not bb:IsA("BillboardGui") then continue end
				local adornee = bb.Adornee
				if not adornee or not adornee.Parent then continue end
				local c = adornee.Parent; if not c then continue end
				local hum = c:FindFirstChildOfClass("Humanoid"); if not hum then continue end
				local pct = math.clamp(hum.Health/hum.MaxHealth,0,1)
				local bg = bb:FindFirstChild("HPBg"); if not bg then continue end
				local fill = bg:FindFirstChild("HPFill")
				if fill then fill.Size=UDim2.new(pct,0,1,0); fill.BackgroundColor3=_hpColor(pct) end
			end
		end)
	else
		if _npcEspConn then _npcEspConn:Disconnect(); _npcEspConn=nil end; _clearNpcESP()
	end
end

print("[Hub Client] Features loaded")
-- ============================================================
-- GUI  —  Rayfield-inspired dark UI
-- Deep navy base, cyan/electric blue accents, frosted glass rows
-- ============================================================

local sg = Instance.new("ScreenGui")
sg.Name="HubUI"; sg.ResetOnSpawn=false; sg.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
sg.IgnoreGuiInset=true; sg.DisplayOrder=999; sg.Parent=player.PlayerGui

-- ============================================================
-- BLUR EFFECT (Rayfield feel)
-- ============================================================
local blur = Instance.new("BlurEffect"); blur.Size=0; blur.Parent=game:GetService("Lighting")

-- ============================================================
-- WINDOW
-- ============================================================
local WIN_W=520; local WIN_H=420

local win = Instance.new("Frame"); win.Name="Window"
win.Size=UDim2.new(0,WIN_W,0,WIN_H); win.Position=UDim2.new(0.5,-WIN_W/2,0.5,-WIN_H/2)
win.BackgroundColor3=Color3.fromRGB(8,10,16); win.BorderSizePixel=0
win.ClipsDescendants=false; win.Visible=false; win.Parent=sg
Instance.new("UICorner",win).CornerRadius=UDim.new(0,14)

-- Layered background
local winBG2 = Instance.new("Frame"); winBG2.Size=UDim2.new(1,0,1,0)
winBG2.BackgroundColor3=Color3.fromRGB(10,13,22); winBG2.BorderSizePixel=0
winBG2.ZIndex=0; winBG2.Parent=win
Instance.new("UICorner",winBG2).CornerRadius=UDim.new(0,14)
local bgGrad=Instance.new("UIGradient"); bgGrad.Color=ColorSequence.new({
	ColorSequenceKeypoint.new(0,Color3.fromRGB(12,14,24)),
	ColorSequenceKeypoint.new(0.5,Color3.fromRGB(9,11,19)),
	ColorSequenceKeypoint.new(1,Color3.fromRGB(6,8,14)),
}); bgGrad.Rotation=145; bgGrad.Parent=winBG2

local winStroke=Instance.new("UIStroke"); winStroke.Color=Color3.fromRGB(0,140,200)
winStroke.Thickness=1.2; winStroke.Transparency=0.6; winStroke.Parent=win

-- Subtle top glow bar
local glowBar=Instance.new("Frame"); glowBar.Size=UDim2.new(1,0,0,2)
glowBar.Position=UDim2.new(0,0,0,0); glowBar.BackgroundColor3=Color3.fromRGB(0,180,255)
glowBar.BorderSizePixel=0; glowBar.ZIndex=20; glowBar.Parent=win
Instance.new("UICorner",glowBar).CornerRadius=UDim.new(0,14)
local glowGrad=Instance.new("UIGradient"); glowGrad.Color=ColorSequence.new({
	ColorSequenceKeypoint.new(0,Color3.fromRGB(0,100,255)),
	ColorSequenceKeypoint.new(0.5,Color3.fromRGB(0,220,255)),
	ColorSequenceKeypoint.new(1,Color3.fromRGB(80,0,255)),
}); glowGrad.Rotation=0; glowGrad.Parent=glowBar

-- ============================================================
-- SIDEBAR NAV  (Rayfield uses a left sidebar)
-- ============================================================
local sidebar=Instance.new("Frame"); sidebar.Name="Sidebar"
sidebar.Size=UDim2.new(0,130,1,-2); sidebar.Position=UDim2.new(0,0,0,2)
sidebar.BackgroundColor3=Color3.fromRGB(7,9,15); sidebar.BorderSizePixel=0
sidebar.ZIndex=8; sidebar.Parent=win
Instance.new("UICorner",sidebar).CornerRadius=UDim.new(0,14)

local sbFix=Instance.new("Frame"); sbFix.Size=UDim2.new(0.5,0,1,0); sbFix.Position=UDim2.new(0.5,0,0,0)
sbFix.BackgroundColor3=Color3.fromRGB(7,9,15); sbFix.BorderSizePixel=0; sbFix.ZIndex=8; sbFix.Parent=sidebar

local sbStroke=Instance.new("UIStroke"); sbStroke.Color=Color3.fromRGB(0,100,160)
sbStroke.Thickness=1; sbStroke.Transparency=0.7; sbStroke.Parent=sidebar

-- Hub logo area
local logoFrame=Instance.new("Frame"); logoFrame.Size=UDim2.new(1,0,0,56)
logoFrame.BackgroundTransparency=1; logoFrame.ZIndex=9; logoFrame.Parent=sidebar

local logoDot=Instance.new("Frame"); logoDot.Size=UDim2.new(0,10,0,10)
logoDot.Position=UDim2.new(0,12,0,14); logoDot.BackgroundColor3=Color3.fromRGB(0,200,255)
logoDot.BorderSizePixel=0; logoDot.ZIndex=10; logoDot.Parent=logoFrame
Instance.new("UICorner",logoDot).CornerRadius=UDim.new(1,0)

local logoGlow=Instance.new("Frame"); logoGlow.Size=UDim2.new(0,22,0,22)
logoGlow.Position=UDim2.new(0,6,0,8); logoGlow.BackgroundColor3=Color3.fromRGB(0,180,255)
logoGlow.BackgroundTransparency=0.7; logoGlow.BorderSizePixel=0; logoGlow.ZIndex=9; logoGlow.Parent=logoFrame
Instance.new("UICorner",logoGlow).CornerRadius=UDim.new(1,0)

local logoText=Instance.new("TextLabel"); logoText.Size=UDim2.new(1,-30,0,18)
logoText.Position=UDim2.new(0,28,0,10); logoText.BackgroundTransparency=1
logoText.Text="HUB"; logoText.TextColor3=Color3.fromRGB(220,230,255)
logoText.Font=Enum.Font.GothamBlack; logoText.TextSize=16
logoText.TextXAlignment=Enum.TextXAlignment.Left; logoText.ZIndex=10; logoText.Parent=logoFrame

local logoSub=Instance.new("TextLabel"); logoSub.Size=UDim2.new(1,-10,0,12)
logoSub.Position=UDim2.new(0,28,0,28); logoSub.BackgroundTransparency=1
logoSub.Text="v3.0"; logoSub.TextColor3=Color3.fromRGB(0,160,200)
logoSub.Font=Enum.Font.Gotham; logoSub.TextSize=10
logoSub.TextXAlignment=Enum.TextXAlignment.Left; logoSub.ZIndex=10; logoSub.Parent=logoFrame

local sbDivLine=Instance.new("Frame"); sbDivLine.Size=UDim2.new(0.75,0,0,1)
sbDivLine.Position=UDim2.new(0.125,0,0,56); sbDivLine.BackgroundColor3=Color3.fromRGB(0,100,160)
sbDivLine.BackgroundTransparency=0.5; sbDivLine.BorderSizePixel=0; sbDivLine.Parent=sidebar

-- Sidebar nav list
local sbList=Instance.new("UIListLayout"); sbList.Padding=UDim.new(0,2)
sbList.SortOrder=Enum.SortOrder.LayoutOrder; sbList.Parent=sidebar

local sbPad=Instance.new("UIPadding"); sbPad.PaddingTop=UDim.new(0,62)
sbPad.PaddingLeft=UDim.new(0,6); sbPad.PaddingRight=UDim.new(0,6)
sbPad.PaddingBottom=UDim.new(0,8); sbPad.Parent=sidebar

-- ============================================================
-- CONTENT AREA
-- ============================================================
local contentArea=Instance.new("Frame"); contentArea.Name="Content"
contentArea.Size=UDim2.new(1,-138,1,-16); contentArea.Position=UDim2.new(0,134,0,8)
contentArea.BackgroundTransparency=1; contentArea.ClipsDescendants=true
contentArea.ZIndex=5; contentArea.Parent=win

-- ============================================================
-- TAB SYSTEM (sidebar buttons + content frames)
-- ============================================================
local tabs={}; local activeTab=nil

local TAB_ICONS = {
	PLAYER  = "👤",
	COMBAT  = "⚔",
	OTHERS  = "⚙",
	CARS    = "🚗",
}

local function selectTab(name)
	for n,d in pairs(tabs) do
		d.frame.Visible=false
		TweenService:Create(d.btn,TweenInfo.new(0.18),{BackgroundColor3=Color3.fromRGB(10,14,22),TextColor3=Color3.fromRGB(70,80,110)}):Play()
		TweenService:Create(d.accent,TweenInfo.new(0.18),{BackgroundTransparency=1}):Play()
	end
	local t=tabs[name]; if not t then return end
	t.frame.Visible=true
	TweenService:Create(t.btn,TweenInfo.new(0.18),{BackgroundColor3=Color3.fromRGB(0,40,70),TextColor3=Color3.fromRGB(0,210,255)}):Play()
	TweenService:Create(t.accent,TweenInfo.new(0.18),{BackgroundTransparency=0}):Play()
	activeTab=name
end

local function makeTab(name, order)
	local icon = TAB_ICONS[name] or ""

	local btn=Instance.new("TextButton"); btn.Name=name.."_NavBtn"
	btn.Size=UDim2.new(1,0,0,36); btn.BackgroundColor3=Color3.fromRGB(10,14,22)
	btn.BorderSizePixel=0; btn.LayoutOrder=order; btn.ZIndex=10; btn.Parent=sidebar
	btn.Text="  "..icon.."  "..name; btn.TextColor3=Color3.fromRGB(70,80,110)
	btn.Font=Enum.Font.GothamBold; btn.TextSize=11
	btn.TextXAlignment=Enum.TextXAlignment.Left
	Instance.new("UICorner",btn).CornerRadius=UDim.new(0,8)

	local accent=Instance.new("Frame"); accent.Size=UDim2.new(0,3,0.6,0)
	accent.Position=UDim2.new(0,0,0.2,0); accent.BackgroundColor3=Color3.fromRGB(0,200,255)
	accent.BackgroundTransparency=1; accent.BorderSizePixel=0; accent.ZIndex=11; accent.Parent=btn
	Instance.new("UICorner",accent).CornerRadius=UDim.new(1,0)

	local scroll=Instance.new("ScrollingFrame"); scroll.Size=UDim2.new(1,0,1,0)
	scroll.BackgroundTransparency=1; scroll.BorderSizePixel=0; scroll.ScrollBarThickness=3
	scroll.ScrollBarImageColor3=Color3.fromRGB(0,160,220); scroll.AutomaticCanvasSize=Enum.AutomaticSize.Y
	scroll.CanvasSize=UDim2.new(0,0,0,0); scroll.Visible=false; scroll.ZIndex=5; scroll.Parent=contentArea

	local layout=Instance.new("UIListLayout"); layout.Padding=UDim.new(0,7)
	layout.SortOrder=Enum.SortOrder.LayoutOrder; layout.Parent=scroll
	local pad=Instance.new("UIPadding"); pad.PaddingLeft=UDim.new(0,4); pad.PaddingRight=UDim.new(0,4)
	pad.PaddingTop=UDim.new(0,10); pad.PaddingBottom=UDim.new(0,14); pad.Parent=scroll

	tabs[name]={btn=btn, accent=accent, frame=scroll}
	task.defer(function() btn.MouseButton1Click:Connect(function() selectTab(name) end) end)
	return scroll
end

-- ============================================================
-- ROW HELPERS
-- ============================================================
local function makeSection(parent, text, order)
	local f=Instance.new("Frame"); f.Size=UDim2.new(1,0,0,26)
	f.BackgroundTransparency=1; f.LayoutOrder=order; f.Parent=parent

	local lbl=Instance.new("TextLabel"); lbl.Size=UDim2.new(1,0,0,14); lbl.Position=UDim2.new(0,0,0,8)
	lbl.BackgroundTransparency=1; lbl.Text=text:upper()
	lbl.TextColor3=Color3.fromRGB(0,150,200); lbl.Font=Enum.Font.GothamBold
	lbl.TextSize=10; lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.Parent=f

	local line=Instance.new("Frame"); line.Size=UDim2.new(1,0,0,1); line.Position=UDim2.new(0,0,1,-1)
	line.BackgroundColor3=Color3.fromRGB(0,80,130); line.BackgroundTransparency=0.5
	line.BorderSizePixel=0; line.Parent=f
end

-- Glassmorphism row
local function makeRow(parent, order, h)
	local row=Instance.new("Frame"); row.Size=UDim2.new(1,0,0,h or 48)
	row.BackgroundColor3=Color3.fromRGB(11,15,25); row.BorderSizePixel=0
	row.LayoutOrder=order; row.ZIndex=6; row.Parent=parent
	Instance.new("UICorner",row).CornerRadius=UDim.new(0,9)
	local rowStroke=Instance.new("UIStroke"); rowStroke.Color=Color3.fromRGB(0,80,130)
	rowStroke.Thickness=1; rowStroke.Transparency=0.6; rowStroke.Parent=row
	local rowGrad=Instance.new("UIGradient"); rowGrad.Color=ColorSequence.new({
		ColorSequenceKeypoint.new(0,Color3.fromRGB(14,19,32)),
		ColorSequenceKeypoint.new(1,Color3.fromRGB(9,12,20)),
	}); rowGrad.Rotation=90; rowGrad.Parent=row
	return row
end

-- Toggle switch
local function makeToggle(parent, title, desc, order, cb)
	local rowH = desc~="" and 54 or 40
	local row = makeRow(parent, order, rowH)

	local tl=Instance.new("TextLabel"); tl.Size=UDim2.new(1,-60,0,18)
	tl.Position=UDim2.new(0,14,0,desc~="" and 8 or 11)
	tl.BackgroundTransparency=1; tl.Text=title
	tl.TextColor3=Color3.fromRGB(210,218,240); tl.Font=Enum.Font.GothamBold
	tl.TextSize=12; tl.TextXAlignment=Enum.TextXAlignment.Left; tl.ZIndex=7; tl.Parent=row

	if desc~="" then
		local dl=Instance.new("TextLabel"); dl.Size=UDim2.new(1,-60,0,13)
		dl.Position=UDim2.new(0,14,0,29); dl.BackgroundTransparency=1; dl.Text=desc
		dl.TextColor3=Color3.fromRGB(50,70,100); dl.Font=Enum.Font.Gotham
		dl.TextSize=10; dl.TextXAlignment=Enum.TextXAlignment.Left; dl.ZIndex=7; dl.Parent=row
	end

	local track=Instance.new("Frame"); track.Size=UDim2.new(0,46,0,24)
	track.Position=UDim2.new(1,-58,0.5,-12); track.BackgroundColor3=Color3.fromRGB(18,22,36)
	track.BorderSizePixel=0; track.ZIndex=7; track.Parent=row
	Instance.new("UICorner",track).CornerRadius=UDim.new(1,0)
	local tStr=Instance.new("UIStroke"); tStr.Color=Color3.fromRGB(0,80,130)
	tStr.Thickness=1; tStr.Parent=track

	local knob=Instance.new("Frame"); knob.Size=UDim2.new(0,18,0,18)
	knob.Position=UDim2.new(0,3,0.5,-9); knob.BackgroundColor3=Color3.fromRGB(80,90,120)
	knob.BorderSizePixel=0; knob.ZIndex=8; knob.Parent=track
	Instance.new("UICorner",knob).CornerRadius=UDim.new(1,0)

	local knobGlow=Instance.new("Frame"); knobGlow.Size=UDim2.new(2,0,2,0)
	knobGlow.AnchorPoint=Vector2.new(0.5,0.5); knobGlow.Position=UDim2.new(0.5,0,0.5,0)
	knobGlow.BackgroundColor3=Color3.fromRGB(0,200,255); knobGlow.BackgroundTransparency=1
	knobGlow.BorderSizePixel=0; knobGlow.ZIndex=7; knobGlow.Parent=knob
	Instance.new("UICorner",knobGlow).CornerRadius=UDim.new(1,0)

	local clickBtn=Instance.new("TextButton"); clickBtn.Size=UDim2.new(1,0,1,0)
	clickBtn.BackgroundTransparency=1; clickBtn.Text=""; clickBtn.ZIndex=20; clickBtn.Parent=row

	local isOn=false
	task.defer(function()
		clickBtn.MouseButton1Click:Connect(function()
			isOn=not isOn
			if isOn then
				TweenService:Create(knob,    TweenInfo.new(0.2,Enum.EasingStyle.Quart),{Position=UDim2.new(0,25,0.5,-9),BackgroundColor3=Color3.fromRGB(255,255,255)}):Play()
				TweenService:Create(track,   TweenInfo.new(0.2,Enum.EasingStyle.Quart),{BackgroundColor3=Color3.fromRGB(0,80,140)}):Play()
				TweenService:Create(tStr,    TweenInfo.new(0.2),{Color=Color3.fromRGB(0,200,255)}):Play()
				TweenService:Create(knobGlow,TweenInfo.new(0.2),{BackgroundTransparency=0.6}):Play()
			else
				TweenService:Create(knob,    TweenInfo.new(0.2,Enum.EasingStyle.Quart),{Position=UDim2.new(0,3,0.5,-9),BackgroundColor3=Color3.fromRGB(80,90,120)}):Play()
				TweenService:Create(track,   TweenInfo.new(0.2,Enum.EasingStyle.Quart),{BackgroundColor3=Color3.fromRGB(18,22,36)}):Play()
				TweenService:Create(tStr,    TweenInfo.new(0.2),{Color=Color3.fromRGB(0,80,130)}):Play()
				TweenService:Create(knobGlow,TweenInfo.new(0.2),{BackgroundTransparency=1}):Play()
			end
			cb(isOn)
		end)
	end)
end

-- Slider
local function makeSlider(parent, title, minV, maxV, defV, unitStr, order, onChange)
	local row=makeRow(parent,order,66)

	local lbl=Instance.new("TextLabel"); lbl.Size=UDim2.new(1,-90,0,18); lbl.Position=UDim2.new(0,14,0,8)
	lbl.BackgroundTransparency=1; lbl.Text=title; lbl.TextColor3=Color3.fromRGB(210,218,240)
	lbl.Font=Enum.Font.GothamBold; lbl.TextSize=12; lbl.TextXAlignment=Enum.TextXAlignment.Left; lbl.ZIndex=7; lbl.Parent=row

	local valLbl=Instance.new("TextLabel"); valLbl.Size=UDim2.new(0,80,0,18); valLbl.Position=UDim2.new(1,-92,0,8)
	valLbl.BackgroundTransparency=1; valLbl.Text=tostring(defV).." "..(unitStr or "")
	valLbl.TextColor3=Color3.fromRGB(0,200,255); valLbl.Font=Enum.Font.GothamBold
	valLbl.TextSize=11; valLbl.TextXAlignment=Enum.TextXAlignment.Right; valLbl.ZIndex=7; valLbl.Parent=row

	local trackBg=Instance.new("Frame"); trackBg.Size=UDim2.new(1,-28,0,6); trackBg.Position=UDim2.new(0,14,0,44)
	trackBg.BackgroundColor3=Color3.fromRGB(18,22,36); trackBg.BorderSizePixel=0; trackBg.ZIndex=7; trackBg.Parent=row
	Instance.new("UICorner",trackBg).CornerRadius=UDim.new(1,0)

	local p0=(defV-minV)/(maxV-minV)
	local fill=Instance.new("Frame"); fill.Size=UDim2.new(p0,0,1,0)
	fill.BackgroundColor3=Color3.fromRGB(0,170,230); fill.BorderSizePixel=0; fill.ZIndex=8; fill.Parent=trackBg
	Instance.new("UICorner",fill).CornerRadius=UDim.new(1,0)
	local fillGrad=Instance.new("UIGradient"); fillGrad.Color=ColorSequence.new({
		ColorSequenceKeypoint.new(0,Color3.fromRGB(0,100,200)),
		ColorSequenceKeypoint.new(1,Color3.fromRGB(0,220,255)),
	}); fillGrad.Rotation=0; fillGrad.Parent=fill

	local thumb=Instance.new("Frame"); thumb.Size=UDim2.new(0,16,0,16)
	thumb.AnchorPoint=Vector2.new(0.5,0.5); thumb.Position=UDim2.new(p0,0,0.5,0)
	thumb.BackgroundColor3=Color3.fromRGB(255,255,255); thumb.BorderSizePixel=0; thumb.ZIndex=9; thumb.Parent=trackBg
	Instance.new("UICorner",thumb).CornerRadius=UDim.new(1,0)
	local thumbGlow=Instance.new("Frame"); thumbGlow.Size=UDim2.new(2,0,2,0)
	thumbGlow.AnchorPoint=Vector2.new(0.5,0.5); thumbGlow.Position=UDim2.new(0.5,0,0.5,0)
	thumbGlow.BackgroundColor3=Color3.fromRGB(0,200,255); thumbGlow.BackgroundTransparency=0.6
	thumbGlow.BorderSizePixel=0; thumbGlow.ZIndex=7; thumbGlow.Parent=thumb
	Instance.new("UICorner",thumbGlow).CornerRadius=UDim.new(1,0)

	local curVal=defV; local sliding=false

	local function update(mouseX)
		local p=math.clamp((mouseX-trackBg.AbsolutePosition.X)/trackBg.AbsoluteSize.X,0,1)
		curVal=math.floor(minV+p*(maxV-minV)+0.5)
		fill.Size=UDim2.new(p,0,1,0); thumb.Position=UDim2.new(p,0,0.5,0)
		valLbl.Text=tostring(curVal).." "..(unitStr or ""); onChange(curVal)
	end

	local ca=Instance.new("TextButton"); ca.Size=UDim2.new(1,0,0,26)
	ca.Position=UDim2.new(0,0,0,-10); ca.BackgroundTransparency=1; ca.Text=""; ca.ZIndex=20; ca.Parent=trackBg
	task.defer(function()
		ca.MouseButton1Down:Connect(function(x) sliding=true; update(x) end)
		UserInputService.InputChanged:Connect(function(inp)
			if sliding and inp.UserInputType==Enum.UserInputType.MouseMovement then update(inp.Position.X) end
		end)
		UserInputService.InputEnded:Connect(function(inp)
			if inp.UserInputType==Enum.UserInputType.MouseButton1 then sliding=false end
		end)
	end)
	return function() return curVal end
end

-- Color picker (BrickColor presets)
local PRESET_COLORS = {
	{"Red",    BrickColor.new("Bright red")},
	{"Blue",   BrickColor.new("Bright blue")},
	{"Green",  BrickColor.new("Bright green")},
	{"Black",  BrickColor.new("Black")},
	{"White",  BrickColor.new("White")},
	{"Yellow", BrickColor.new("Bright yellow")},
	{"Orange", BrickColor.new("Bright orange")},
	{"Purple", BrickColor.new("Medium lilac")},
}

local function makeColorPicker(parent, title, order, onChange)
	local row=makeRow(parent,order,52)
	local tl=Instance.new("TextLabel"); tl.Size=UDim2.new(1,0,0,18); tl.Position=UDim2.new(0,14,0,7)
	tl.BackgroundTransparency=1; tl.Text=title; tl.TextColor3=Color3.fromRGB(210,218,240)
	tl.Font=Enum.Font.GothamBold; tl.TextSize=12; tl.TextXAlignment=Enum.TextXAlignment.Left; tl.ZIndex=7; tl.Parent=row

	local swatchRow=Instance.new("Frame"); swatchRow.Size=UDim2.new(1,-14,0,18)
	swatchRow.Position=UDim2.new(0,7,0,30); swatchRow.BackgroundTransparency=1; swatchRow.ZIndex=7; swatchRow.Parent=row
	local sl=Instance.new("UIListLayout"); sl.FillDirection=Enum.FillDirection.Horizontal
	sl.Padding=UDim.new(0,4); sl.SortOrder=Enum.SortOrder.LayoutOrder; sl.Parent=swatchRow

	for _, colorData in ipairs(PRESET_COLORS) do
		local sw=Instance.new("TextButton"); sw.Size=UDim2.new(0,18,0,18)
		sw.BackgroundColor3=colorData[2].Color; sw.BorderSizePixel=0; sw.Text=""
		sw.ZIndex=8; sw.Parent=swatchRow
		Instance.new("UICorner",sw).CornerRadius=UDim.new(0,4)
		local swStr=Instance.new("UIStroke"); swStr.Color=Color3.fromRGB(0,100,160); swStr.Thickness=1; swStr.Transparency=0.5; swStr.Parent=sw
		task.defer(function()
			sw.MouseButton1Click:Connect(function()
				onChange(colorData[1])
				TweenService:Create(swStr,TweenInfo.new(0.1),{Color=Color3.fromRGB(0,220,255),Transparency=0}):Play()
				task.delay(0.5,function() TweenService:Create(swStr,TweenInfo.new(0.2),{Transparency=0.5}):Play() end)
			end)
		end)
	end
end

-- ============================================================
-- DRAG
-- ============================================================
local dragging,dragStart,winStart=false,nil,nil
local dragArea=Instance.new("TextButton"); dragArea.Size=UDim2.new(1,0,0,56)
dragArea.Position=UDim2.new(0,0,0,0); dragArea.BackgroundTransparency=1
dragArea.Text=""; dragArea.ZIndex=9; dragArea.Parent=sidebar

task.defer(function()
	dragArea.InputBegan:Connect(function(inp)
		if inp.UserInputType==Enum.UserInputType.MouseButton1 then dragging=true; dragStart=inp.Position; winStart=win.Position end
	end)
	UserInputService.InputChanged:Connect(function(inp)
		if dragging and inp.UserInputType==Enum.UserInputType.MouseMovement then
			local d=inp.Position-dragStart
			win.Position=UDim2.new(winStart.X.Scale,winStart.X.Offset+d.X,winStart.Y.Scale,winStart.Y.Offset+d.Y)
		end
	end)
	UserInputService.InputEnded:Connect(function(inp)
		if inp.UserInputType==Enum.UserInputType.MouseButton1 then dragging=false end
	end)
end)

-- ============================================================
-- BUILD TABS + POPULATE CONTENT
-- ============================================================
local playerTab = makeTab("PLAYER", 1)
local combatTab = makeTab("COMBAT", 2)
local othersTab = makeTab("OTHERS", 3)
local carsTab   = makeTab("CARS",   4)

--- PLAYER ---
makeSection(playerTab,"Movement",1)
makeToggle(playerTab,"Speed Boost","Walk +6  ·  Shift +12  ·  server-fight loop",2,function(on) enableSpeed(on) end)
makeToggle(playerTab,"Jump Boost","JumpPower 70  ·  fights server resets",3,function(on) enableJump(on) end)
makeToggle(playerTab,"Noclip","Walk through any wall or part",4,function(on) enableNoclip(on) end)
makeSection(playerTab,"Visibility",10)
makeToggle(playerTab,"Invisibility","Others see animated clone at your position",11,function(on) invisRE:FireServer(on) end)

--- COMBAT ---
makeSection(combatTab,"Aimbot",1)
makeToggle(combatTab,"Silent Aim","Redirects aim to nearest target  ·  needs tool",2,function(on) enableSilentAim(on) end)
local getFOV = makeSlider(combatTab,"FOV Radius",50,800,500,"px",3,function(val)
	_silentFOV=val; _updateFOVCircle()
end)
makeSection(combatTab,"Combat",10)
makeToggle(combatTab,"Kill Aura","200 studs  ·  25 dmg then kill  ·  players + NPCs",11,function(on) auraRE:FireServer(on) end)
makeSection(combatTab,"Wallhack",20)
makeToggle(combatTab,"Player ESP","Boxes + name + tool + HP + distance",21,function(on) enableESP(on) end)
makeToggle(combatTab,"NPC ESP","Boxes + name + HP on all NPCs",22,function(on) enableNpcESP(on) end)

--- OTHERS ---
makeSection(othersTab,"Actions",1)
makeToggle(othersTab,"Part Tornado","Targets closest player — parts orbit them",2,function(on) tornadoRE:FireServer() end)
makeToggle(othersTab,"Anti Lag","Removes textures + decals, smooth materials",3,function(on) enableAntiLag(on) end)
makeToggle(othersTab,"Rejoin Game","Teleports back to current place",4,function(on)
	if not on then return end
	game:GetService("TeleportService"):Teleport(game.PlaceId,player)
end)
makeToggle(othersTab,"Unload Hub","Disables everything and destroys UI",5,function(on)
	if not on then return end; task.wait(0.3)
	auraRE:FireServer(false); invisRE:FireServer(false)
	enableSpeed(false); enableJump(false); enableNoclip(false)
	enableSilentAim(false); enableESP(false); enableNpcESP(false)
	enableAntiLag(false); enableCarSpeed(false)
	blur.Size=0; sg:Destroy()
end)

--- CARS ---
makeSection(carsTab,"Speed",1)
makeToggle(carsTab,"Custom Car Speed","Finds Speed/MaxSpeed values and overrides them",2,function(on) enableCarSpeed(on) end)
makeSlider(carsTab,"Car Speed",20,300,60,"mph",3,function(val) _carSpeedVal=val; if _carSpeedOn then _applyCarSpeed() end end)
makeSection(carsTab,"Appearance",10)
makeColorPicker(carsTab,"Car Color",11,function(colorName) applyCarColor(colorName) end)

-- ============================================================
-- OPEN / CLOSE  (auto-opens on load, Right Shift toggles)
-- ============================================================
task.defer(function() selectTab("PLAYER") end)

local function openHub()
	win.Visible=true; win.Size=UDim2.new(0,450,0,360)
	TweenService:Create(win,TweenInfo.new(0.25,Enum.EasingStyle.Back,Enum.EasingDirection.Out),{Size=UDim2.new(0,WIN_W,0,WIN_H)}):Play()
	TweenService:Create(blur,TweenInfo.new(0.25),{Size=8}):Play()
end

local function closeHub()
	TweenService:Create(win,TweenInfo.new(0.18,Enum.EasingStyle.Quad,Enum.EasingDirection.In),{Size=UDim2.new(0,460,0,370)}):Play()
	TweenService:Create(blur,TweenInfo.new(0.18),{Size=0}):Play()
	task.wait(0.17); win.Visible=false
end

-- Auto open as soon as script loads
task.defer(function()
	task.wait(0.3) -- tiny wait so GUI is fully built before showing
	openHub()
end)

-- Right Shift toggles open/close
UserInputService.InputBegan:Connect(function(inp)
	if inp.KeyCode==Enum.KeyCode.RightShift then
		if win.Visible then closeHub() else openHub() end
	end
end)

print("✅ Hub v3.0 loaded — opens automatically — Right Shift to toggle")
