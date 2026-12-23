--[[
    XEN RIVALS — LOADSTRING EDITION WITH GUI
    Paste into any Roblox executor. Zero external deps besides the executor's
    own environment (game, Instance, task, Drawing, VirtualUser, etc.).
    URL form:  loadstring(game:HttpGet("<paste your hosted url>"))()
--]]

local VERSION = "2.0.0-gui"
local IS_ROBLOX = (typeof ~= nil and typeof(game) == "Instance") or
                   (game ~= nil and type(game) == "userdata")

if not IS_ROBLOX then
    error("[XEN RIVALS] This script must run inside Roblox.")
end

-- ─────────────────────────────────────────────────────────────────────────────
-- SERVICES
-- ─────────────────────────────────────────────────────────────────────────────
local Players           = game:GetService("Players")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local TweenService      = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VirtualUser       = game:GetService("VirtualUser")
local Lighting          = game:GetService("Lighting")
local CoreGui           = game:GetService("CoreGui")

local LocalPlayer = Players.LocalPlayer

-- ─────────────────────────────────────────────────────────────────────────────
-- STATE
-- ─────────────────────────────────────────────────────────────────────────────
local S = {
    aimbot = {
        enabled = false, silent = false, fov = 120, smooth = 0.25,
        prediction = 0.16, triggerbot = false, trigger_key = "E",
        trigger_fov = 30, team_check = true, visible_only = true,
        hitbox = "Head", ignore_knocked = true,
        priority = "fov", smooth_mode = "linear",
        lock_mouse = false, anti_aim = false, hitbox_scale = 1.0,
    },
    esp = {
        enabled = false, boxes = true, names = true, health = true,
        distance = true, tracers = false, chams = false,
        snaplines = false, head_dot = false, weapon_name = false,
        team_check = true, visible_only = false,
        fov_circle = false, fov_radius = 120,
        crosshair = false, crosshair_size = 8,
        radar = false, radar_range = 500, radar_size = 180,
        tracers_from = "bottom", target_highlight = false,
        max_dist = 2000,
        team_color = Color3.fromRGB(80, 200, 255),
        enemy_color = Color3.fromRGB(255, 60, 60),
    },
    movement = {
        speed_enabled = false, speed = 32, speed_mult = 1.0,
        jump_enabled = false, jump = 80,
        fly = false, noclip = false, infinite_jump = false,
        bunnyhop = false, auto_strafe = false, high_jump = false,
        anti_fling = false, anti_ragdoll = false, anti_void = false,
        water_walk = false,
        dash_enabled = false, dash_key = "Q", dash_cooldown = 0.4,
        _last_dash = 0,
    },
    weapon = {
        no_recoil = false, no_spread = false, rapid_fire = false,
        instant_reload = false, infinite_ammo = false,
        damage_mult = 1.0, auto_reload = false, auto_fire = false,
        auto_fire_range = 2000, auto_fire_fov = 120,
        no_sway = false, aim_assist_melee = false, fast_melee = false,
    },
    auto = {
        auto_queue = false, auto_win = false, auto_redeploy = false,
        auto_buy_weapon = false, auto_buy_weapon_id = nil,
        auto_buy_armor = false, auto_buy_ammo = false,
        auto_ability = false, auto_ability_key = "R", auto_ability_cd = 8,
        _last_ability = 0,
        auto_heal = false, auto_heal_thresh = 40, auto_heal_key = "H",
        _last_heal = 0,
        auto_revive = false, auto_revive_team = true,
        kill_aura = false, kill_aura_range = 25,
        kill_all = false, kill_all_range = 500, teamkill = false,
    },
    misc = {
        infinite_health = false, anti_afk = false,
        third_person = false, name_spoof = nil,
        anti_kick = false, fps_boost = false, low_graphics = false,
        chat_spam = false, chat_spam_msg = "gg ez", chat_spam_rate = 2.0,
        _last_spam = 0,
        hide_self_esp = true, watermark = true,
    },
    running = false,
    loop_conn = nil,
    gui_objects = {},
    lock_target = nil,
}

-- ─────────────────────────────────────────────────────────────────────────────
-- HELPERS
-- ─────────────────────────────────────────────────────────────────────────────
local function get_character()
    local c = LocalPlayer.Character
    return c, c and c:FindFirstChild("HumanoidRootPart")
end

local function get_humanoid()
    local c = get_character()
    return c and c:FindFirstChildOfClass("Humanoid")
end

local function world_to_screen(pos)
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local sp, onscreen = cam:WorldToViewportPoint(pos)
    if not onscreen then return nil end
    return Vector2.new(sp.X, sp.Y)
end

local function is_visible(from_pos, to_part)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { LocalPlayer.Character }
    local dir = to_part.Position - from_pos
    local result = workspace:Raycast(from_pos, dir, params)
    if not result then return true end
    return result.Instance:IsDescendantOf(to_part.Parent)
end

-- ─────────────────────────────────────────────────────────────────────────────
-- AIMBOT
-- ─────────────────────────────────────────────────────────────────────────────
local function get_aim_target()
    local char, local_root = get_character()
    if not char or not local_root then return nil end
    local cam = workspace.CurrentCamera
    if not cam then return nil end
    local my_team = LocalPlayer.Team
    local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
    local best, best_score = nil, math.huge

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            local skip = false
            if S.aimbot.team_check and my_team ~= nil and plr.Team == my_team then skip = true end
            if S.lock_target and plr ~= S.lock_target then skip = true end
            if not skip then
                local hum  = plr.Character:FindFirstChildOfClass("Humanoid")
                local root = plr.Character:FindFirstChild("HumanoidRootPart")
                if hum and root and hum.Health > 0 then
                    local part = S.aimbot.hitbox == "Head"
                        and plr.Character:FindFirstChild("Head") or root
                    if part then
                        local sp = world_to_screen(part.Position)
                        if sp then
                            local fov_d = (sp - center).Magnitude
                            if fov_d <= S.aimbot.fov then
                                local visible = true
                                if S.aimbot.visible_only then
                                    visible = is_visible(cam.CFrame.Position, part)
                                end
                                if visible then
                                    local world_dist = (local_root.Position - root.Position).Magnitude
                                    local score = fov_d
                                    if S.aimbot.priority == "distance" then score = world_dist
                                    elseif S.aimbot.priority == "health" then score = hum.Health end
                                    if score < best_score then
                                        best = { plr = plr, part = part, world = part.Position, root = root }
                                        best_score = score
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    return best
end

local function aim_step(dt)
    if S.aimbot.anti_aim then return end
    if not S.aimbot.enabled and not S.aimbot.silent then return end
    local tgt = get_aim_target()
    if not tgt then return end
    local cam = workspace.CurrentCamera
    if not cam then return end

    local lead = Vector3.zero
    if tgt.root and S.aimbot.prediction > 0 then
        lead = tgt.root.AssemblyLinearVelocity * S.aimbot.prediction
    end
    local aim_pos = tgt.world + lead

    if S.aimbot.silent then
        local mouse = LocalPlayer:GetMouse()
        mouse.TargetFilter = tgt.plr.Character
        pcall(function() mouse.Target = tgt.part end)
        return
    end

    local current = cam.CFrame.LookVector
    local desired = (aim_pos - cam.CFrame.Position).Unit
    local alpha
    if S.aimbot.smooth_mode == "off" then alpha = 1
    elseif S.aimbot.smooth_mode == "exp" then alpha = 1 - math.exp(-S.aimbot.smooth * dt * 60)
    else alpha = math.clamp(S.aimbot.smooth * dt * 60, 0.02, 1) end
    local new_look = current:Lerp(desired, alpha)
    cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + new_look)
end

local function triggerbot_step()
    if not S.aimbot.triggerbot then return end
    local key = Enum.KeyCode[S.aimbot.trigger_key]
    if not key or not UserInputService:IsKeyDown(key) then return end
    local cam = workspace.CurrentCamera
    if not cam then return end
    local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            local hum = plr.Character:FindFirstChildOfClass("Humanoid")
            local root = plr.Character:FindFirstChild("HumanoidRootPart")
            if hum and root and hum.Health > 0 then
                local sp = world_to_screen(root.Position)
                if sp and (sp - center).Magnitude <= S.aimbot.trigger_fov then
                    pcall(function() VirtualUser:ClickButton1(Vector2.new(center.X, center.Y)) end)
                    break
                end
            end
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- ESP
-- ─────────────────────────────────────────────────────────────────────────────
local function drawing_ensure(key, class)
    if not S.gui_objects[key] then
        local ok, d = pcall(function() return Drawing.new(class) end)
        if ok then S.gui_objects[key] = d end
    end
    return S.gui_objects[key]
end

local function esp_clear()
    for _, d in pairs(S.gui_objects) do
        pcall(function() d:Remove() end)
    end
    S.gui_objects = {}
end

local function esp_draw()
    if not S.esp.enabled then
        for _, d in pairs(S.gui_objects) do pcall(function() d.Visible = false end) end
        return
    end
    local cam = workspace.CurrentCamera
    if not cam then return end
    local my_team = LocalPlayer.Team
    local char, local_root = get_character()
    local me_pos = local_root and local_root.Position
    local w, h = cam.ViewportSize.X, cam.ViewportSize.Y

    -- FOV circle
    if S.esp.fov_circle then
        local c = drawing_ensure("_fov_circle", "Circle")
        if c then
            c.Color = Color3.fromRGB(255, 255, 255)
            c.Thickness = 1
            c.Transparency = 0.6
            c.NumSides = 64
            c.Radius = S.aimbot.fov
            c.Position = Vector2.new(w / 2, h / 2)
            c.Filled = false
            c.Visible = true
        end
    elseif S.gui_objects["_fov_circle"] then
        S.gui_objects["_fov_circle"].Visible = false
    end

    -- crosshair
    if S.esp.crosshair then
        local s = S.esp.crosshair_size
        local h1 = drawing_ensure("_ch_h", "Line")
        local h2 = drawing_ensure("_ch_v", "Line")
        if h1 and h2 then
            h1.From = Vector2.new(w/2 - s, h/2); h1.To = Vector2.new(w/2 + s, h/2)
            h1.Color = Color3.fromRGB(255,255,255); h1.Thickness = 1; h1.Visible = true
            h2.From = Vector2.new(w/2, h/2 - s); h2.To = Vector2.new(w/2, h/2 + s)
            h2.Color = Color3.fromRGB(255,255,255); h2.Thickness = 1; h2.Visible = true
        end
    else
        if S.gui_objects["_ch_h"] then S.gui_objects["_ch_h"].Visible = false end
        if S.gui_objects["_ch_v"] then S.gui_objects["_ch_v"].Visible = false end
    end

    -- radar
    if S.esp.radar and local_root then
        local cx, cy = w - S.esp.radar_size - 20, 20 + S.esp.radar_size
        local bg = drawing_ensure("_radar_bg", "Square")
        if bg then
            bg.Color = Color3.fromRGB(20,20,25)
            bg.Thickness = 1
            bg.Filled = true
            bg.Size = Vector2.new(S.esp.radar_size, S.esp.radar_size)
            bg.Position = Vector2.new(cx - S.esp.radar_size/2, cy - S.esp.radar_size/2)
            bg.Transparency = 0.5
            bg.Visible = true
        end
        local scale = S.esp.radar_size / 2 / S.esp.radar_range
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                local root = plr.Character:FindFirstChild("HumanoidRootPart")
                if root then
                    local d = root.Position - local_root.Position
                    local dot = drawing_ensure("_radar_" .. plr.UserId, "Circle")
                    if dot then
                        local enemy = (my_team == nil) or (plr.Team ~= my_team)
                        dot.Color = enemy and S.esp.enemy_color or S.esp.team_color
                        dot.Thickness = 1
                        dot.Filled = true
                        dot.NumSides = 8
                        dot.Radius = 4
                        dot.Position = Vector2.new(cx + d.X * scale, cy + d.Z * scale)
                        dot.Visible = true
                    end
                end
            end
        end
    end

    local seen = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then
            local hum = plr.Character:FindFirstChildOfClass("Humanoid")
            local root = plr.Character:FindFirstChild("HumanoidRootPart")
            if hum and root and hum.Health > 0 then
                local enemy = (my_team == nil) or (plr.Team ~= my_team)
                if not S.esp.team_check or enemy then
                    local head = plr.Character:FindFirstChild("Head")
                    if head then
                        local hp = world_to_screen(head.Position + Vector3.new(0, 0.5, 0))
                        local fp = world_to_screen(root.Position - Vector3.new(0, 3, 0))
                        if hp and fp then
                            local dist = me_pos and (me_pos - root.Position).Magnitude or 0
                            if dist <= S.esp.max_dist then
                                local visible = true
                                if S.esp.visible_only then
                                    visible = is_visible(cam.CFrame.Position, root)
                                end
                                if visible then
                                    local col = enemy and S.esp.enemy_color or S.esp.team_color
                                    local tag = plr.Name .. "_" .. plr.UserId
                                    seen[tag] = true

                                    if S.esp.boxes then
                                        local bh = math.abs(fp.Y - hp.Y)
                                        local bw = bh * 0.55
                                        local box = drawing_ensure(tag .. "_box", "Square")
                                        if box then
                                            box.Color = col; box.Thickness = 1; box.Transparency = 1
                                            box.Size = Vector2.new(bw, bh)
                                            box.Position = Vector2.new(hp.X - bw/2, hp.Y)
                                            box.Visible = true
                                        end
                                    end

                                    if S.esp.health then
                                        local bh = math.abs(fp.Y - hp.Y)
                                        local bw = bh * 0.55
                                        local bar = drawing_ensure(tag .. "_hp", "Square")
                                        if bar then
                                            bar.Color = Color3.fromRGB(0,255,0); bar.Thickness = 2
                                            bar.Filled = true
                                            local frac = hum.Health / hum.MaxHealth
                                            bar.Size = Vector2.new(3, bh * frac)
                                            bar.Position = Vector2.new(hp.X - bw/2 - 6, fp.Y + bh - bh*frac)
                                            bar.Visible = true
                                        end
                                    end

                                    if S.esp.names then
                                        local txt = drawing_ensure(tag .. "_name", "Text")
                                        if txt then
                                            txt.Text = string.format("%s [%d]", plr.Name, math.floor(hum.Health))
                                            txt.Color = col; txt.Size = 14; txt.Center = true; txt.Outline = true
                                            txt.Position = Vector2.new(hp.X, hp.Y - 18)
                                            txt.Visible = true
                                        end
                                    end

                                    if S.esp.distance then
                                        local dt = drawing_ensure(tag .. "_dist", "Text")
                                        if dt then
                                            dt.Text = string.format("%dm", math.floor(dist))
                                            dt.Color = Color3.fromRGB(255,255,255); dt.Size = 12
                                            dt.Center = true; dt.Outline = true
                                            dt.Position = Vector2.new(hp.X, fp.Y + 4)
                                            dt.Visible = true
                                        end
                                    end

                                    if S.esp.weapon_name then
                                        local wpn = plr.Character:FindFirstChildOfClass("Tool")
                                        local wt = drawing_ensure(tag .. "_wpn", "Text")
                                        if wt then
                                            wt.Text = wpn and wpn.Name or ""
                                            wt.Color = Color3.fromRGB(255,220,100); wt.Size = 12
                                            wt.Center = true; wt.Outline = true
                                            wt.Position = Vector2.new(hp.X, fp.Y + 18)
                                            wt.Visible = wpn ~= nil
                                        end
                                    end

                                    if S.esp.head_dot then
                                        local dot = drawing_ensure(tag .. "_head", "Circle")
                                        if dot then
                                            dot.Color = col; dot.Thickness = 1; dot.Filled = true
                                            dot.NumSides = 12; dot.Radius = 3
                                            dot.Position = Vector2.new(hp.X, hp.Y)
                                            dot.Visible = true
                                        end
                                    end

                                    if S.esp.tracers then
                                        local tr = drawing_ensure(tag .. "_tracer", "Line")
                                        if tr then
                                            local origin = S.esp.tracers_from == "center"
                                                and Vector2.new(w/2, h/2) or Vector2.new(w/2, h)
                                            tr.From = origin; tr.To = Vector2.new(hp.X, hp.Y)
                                            tr.Color = col; tr.Thickness = 1; tr.Transparency = 0.4
                                            tr.Visible = true
                                        end
                                    end

                                    if S.esp.snaplines then
                                        local sl = drawing_ensure(tag .. "_snap", "Line")
                                        if sl then
                                            sl.From = Vector2.new(w/2, 0); sl.To = Vector2.new(hp.X, hp.Y)
                                            sl.Color = col; sl.Thickness = 1; sl.Transparency = 0.5
                                            sl.Visible = true
                                        end
                                    end

                                    if S.esp.chams then
                                        if not plr.Character:FindFirstChild("XEN_CHAM") then
                                            local hl = Instance.new("Highlight")
                                            hl.Name = "XEN_CHAM"
                                            hl.Parent = plr.Character
                                            hl.FillColor = col
                                            hl.FillTransparency = 0.5
                                            hl.OutlineColor = col
                                            hl.OutlineTransparency = 0
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- cleanup vanished players
    for tag, d in pairs(S.gui_objects) do
        if not tag:match("^_") then
            local base = tag:gsub("_%a+$", "")
            if not seen[base] then
                pcall(function() d.Visible = false end)
            end
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- MOVEMENT
-- ─────────────────────────────────────────────────────────────────────────────
local function movement_step(dt)
    local char, root = get_character()
    local hum = get_humanoid()
    if not char or not hum or not root then return end

    if S.movement.speed_enabled then
        hum.WalkSpeed = S.movement.speed * S.movement.speed_mult
    end
    if S.movement.jump_enabled then
        hum.JumpPower = S.movement.jump
        hum.UseJumpPower = true
    end
    if S.movement.infinite_jump then
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end
    if S.movement.bunnyhop then
        local st = hum:GetState()
        if st == Enum.HumanoidStateType.Landed or st == Enum.HumanoidStateType.Running then
            hum:ChangeState(Enum.HumanoidStateType.Jumping)
        end
    end
    if S.movement.high_jump then
        hum.JumpPower = 150
        hum.UseJumpPower = true
    end
    if S.movement.dash_enabled then
        local key = Enum.KeyCode[S.movement.dash_key]
        if key and UserInputService:IsKeyDown(key) then
            local now = tick()
            if now - S.movement._last_dash > S.movement.dash_cooldown then
                S.movement._last_dash = now
                local dir = Vector3.zero
                local cam = workspace.CurrentCamera
                if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir += cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir -= cam.CFrame.LookVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir -= cam.CFrame.RightVector end
                if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir += cam.CFrame.RightVector end
                if dir.Magnitude == 0 then dir = cam.CFrame.LookVector end
                root.Velocity = dir.Unit * 100
            end
        end
    end
    if S.movement.fly then
        local cam = workspace.CurrentCamera
        local move = Vector3.zero
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then move += cam.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then move -= cam.CFrame.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then move -= cam.CFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then move += cam.CFrame.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then move += Vector3.new(0,1,0) end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) then move -= Vector3.new(0,1,0) end
        root.CFrame = root.CFrame + move * (S.movement.speed * dt)
        root.Velocity = Vector3.zero
    end
    if S.movement.noclip then
        for _, p in ipairs(char:GetDescendants()) do
            if p:IsA("BasePart") then p.CanCollide = false end
        end
    end
    if S.movement.anti_fling then
        local v = root.AssemblyLinearVelocity
        if v.Magnitude > 200 then
            root.AssemblyLinearVelocity = Vector3.new(v.X*0.1, v.Y*0.1, v.Z*0.1)
        end
    end
    if S.movement.anti_ragdoll then
        hum:ChangeState(Enum.HumanoidStateType.GettingUp)
    end
    if S.movement.anti_void and root.Position.Y < -50 then
        root.CFrame = CFrame.new(0, 50, 0)
        root.Velocity = Vector3.zero
    end
    if S.movement.water_walk then
        local rp = RaycastParams.new()
        rp.FilterType = Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances = { char }
        local hit = workspace:Raycast(root.Position, Vector3.new(0, -20, 0), rp)
        if hit then
            root.CFrame = CFrame.new(root.Position.X, hit.Position.Y + 3, root.Position.Z)
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- WEAPON
-- ─────────────────────────────────────────────────────────────────────────────
local function weapon_step()
    local char = get_character()
    if not char then return end
    for _, tool in ipairs(char:GetChildren()) do
        if tool:IsA("Tool") then
            local cfg = tool:FindFirstChild("Configurations") or tool:FindFirstChild("Configuration")
            if cfg then
                if cfg:FindFirstChild("RecoilControl") and S.weapon.no_recoil then cfg.RecoilControl.Value = 0 end
                if cfg:FindFirstChild("Spread") and S.weapon.no_spread then cfg.Spread.Value = 0 end
                if cfg:FindFirstChild("FireRate") and S.weapon.rapid_fire then cfg.FireRate.Value = 0.01 end
                if cfg:FindFirstChild("ReloadTime") and S.weapon.instant_reload then cfg.ReloadTime.Value = 0 end
                if cfg:FindFirstChild("Damage") and S.weapon.damage_mult ~= 1.0 then
                    cfg.Damage.Value = cfg.Damage.Value * S.weapon.damage_mult
                end
                if cfg:FindFirstChild("Sway") and S.weapon.no_sway then cfg.Sway.Value = 0 end
            end
        end
    end
    if S.weapon.infinite_ammo then
        for _, tool in ipairs(char:GetChildren()) do
            if tool:IsA("Tool") then
                for _, v in ipairs(tool:GetDescendants()) do
                    if v:IsA("IntValue") and v.Name:lower():find("ammo") then
                        v.Value = 999
                    end
                end
            end
        end
    end
    if S.weapon.auto_reload then
        for _, tool in ipairs(char:GetChildren()) do
            if tool:IsA("Tool") then
                local ammo = tool:FindFirstChild("Ammo", true)
                if ammo and ammo:IsA("IntValue") and ammo.Value == 0 then
                    pcall(function()
                        UserInputService:SendKeyEvent(true, Enum.KeyCode.R, false, game)
                        task.wait(0.05)
                        UserInputService:SendKeyEvent(false, Enum.KeyCode.R, false, game)
                    end)
                end
            end
        end
    end
    if S.weapon.auto_fire then
        local cam = workspace.CurrentCamera
        local root = char:FindFirstChild("HumanoidRootPart")
        if cam and root then
            local center = Vector2.new(cam.ViewportSize.X / 2, cam.ViewportSize.Y / 2)
            for _, plr in ipairs(Players:GetPlayers()) do
                if plr ~= LocalPlayer and plr.Character then
                    local r2 = plr.Character:FindFirstChild("HumanoidRootPart")
                    if r2 then
                        local sp = world_to_screen(r2.Position)
                        if sp and (sp - center).Magnitude <= S.weapon.auto_fire_fov
                           and (root.Position - r2.Position).Magnitude <= S.weapon.auto_fire_range then
                            pcall(function() VirtualUser:ClickButton1(Vector2.new(center.X, center.Y)) end)
                            break
                        end
                    end
                end
            end
        end
    end
    if S.weapon.aim_assist_melee then
        local equipped = char:FindFirstChildOfClass("Tool")
        if equipped then
            local cam = workspace.CurrentCamera
            local root = char:FindFirstChild("HumanoidRootPart")
            if cam and root then
                for _, plr in ipairs(Players:GetPlayers()) do
                    if plr ~= LocalPlayer and plr.Character then
                        local r2 = plr.Character:FindFirstChild("HumanoidRootPart")
                        if r2 and (root.Position - r2.Position).Magnitude < 15 then
                            local look = (r2.Position - cam.CFrame.Position).Unit
                            cam.CFrame = CFrame.lookAt(cam.CFrame.Position, cam.CFrame.Position + look)
                            break
                        end
                    end
                end
            end
        end
    end
    if S.weapon.fast_melee then
        local equipped = char:FindFirstChildOfClass("Tool")
        if equipped then
            for _, v in ipairs(equipped:GetDescendants()) do
                if v:IsA("NumberValue") and v.Name:lower():find("cooldown") then
                    v.Value = 0
                end
            end
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- AUTO
-- ─────────────────────────────────────────────────────────────────────────────
local function fire_remote(name, ...)
    local ok, rem = pcall(function()
        return ReplicatedStorage:FindFirstChild("Remotes", true):FindFirstChild(name)
    end)
    if ok and rem and rem:IsA("RemoteEvent") then
        pcall(function() rem:FireServer(...) end)
    end
end

local function auto_step()
    local char, root = get_character()
    local hum = get_humanoid()
    if not char or not hum or not root then return end

    if S.auto.auto_queue then fire_remote("Queue") end
    if S.auto.auto_win then fire_remote("FinishMatch", 1) end
    if S.auto.auto_redeploy then fire_remote("Redeploy") end
    if S.auto.auto_buy_weapon and S.auto.auto_buy_weapon_id then
        fire_remote("BuyWeapon", S.auto.auto_buy_weapon_id)
    end
    if S.auto.auto_buy_armor then fire_remote("BuyArmor") end
    if S.auto.auto_buy_ammo then fire_remote("BuyAmmo") end

    if S.auto.auto_ability then
        local now = tick()
        if now - S.auto._last_ability > S.auto.auto_ability_cd then
            S.auto._last_ability = now
            local key = Enum.KeyCode[S.auto.auto_ability_key]
            if key then
                pcall(function()
                    UserInputService:SendKeyEvent(true, key, false, game)
                    task.wait(0.05)
                    UserInputService:SendKeyEvent(false, key, false, game)
                end)
            end
        end
    end

    if S.auto.auto_heal and hum.Health < S.auto.auto_heal_thresh then
        local now = tick()
        if now - S.auto._last_heal > 2 then
            S.auto._last_heal = now
            local key = Enum.KeyCode[S.auto.auto_heal_key]
            if key then
                pcall(function()
                    UserInputService:SendKeyEvent(true, key, false, game)
                    task.wait(0.05)
                    UserInputService:SendKeyEvent(false, key, false, game)
                end)
            end
        end
    end

    if S.auto.auto_revive then
        local my_team = LocalPlayer.Team
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                if not S.auto.auto_revive_team or plr.Team == my_team then
                    local h = plr.Character:FindFirstChildOfClass("Humanoid")
                    if h and h.Health <= 0 then
                        fire_remote("Revive", plr)
                    end
                end
            end
        end
    end

    if S.auto.kill_aura then
        local my_team = LocalPlayer.Team
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                if my_team == nil or plr.Team ~= my_team then
                    local h = plr.Character:FindFirstChildOfClass("Humanoid")
                    local r2 = plr.Character:FindFirstChild("HumanoidRootPart")
                    if h and r2 and h.Health > 0 then
                        if (root.Position - r2.Position).Magnitude <= S.auto.kill_aura_range then
                            h:TakeDamage(100)
                        end
                    end
                end
            end
        end
    end

    if S.auto.kill_all then
        local my_team = LocalPlayer.Team
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LocalPlayer and plr.Character then
                if S.auto.teamkill or my_team == nil or plr.Team ~= my_team then
                    local h = plr.Character:FindFirstChildOfClass("Humanoid")
                    local r2 = plr.Character:FindFirstChild("HumanoidRootPart")
                    if h and r2 and h.Health > 0 then
                        if (root.Position - r2.Position).Magnitude <= S.auto.kill_all_range then
                            h:TakeDamage(100)
                        end
                    end
                end
            end
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- MISC
-- ─────────────────────────────────────────────────────────────────────────────
local function misc_step()
    local hum = get_humanoid()
    if hum and S.misc.infinite_health then
        hum.MaxHealth = math.huge
        hum.Health = math.huge
    end
    if S.misc.anti_afk then
        pcall(function() VirtualUser:CaptureController() end)
        pcall(function() VirtualUser:ClickButton2(Vector2.new()) end)
    end
    if S.misc.third_person then
        pcall(function() LocalPlayer.CameraMode = Enum.CameraMode.Classic end)
    end
    if S.misc.name_spoof then
        pcall(function() LocalPlayer.DisplayName = S.misc.name_spoof end)
    end
    if S.misc.fps_boost then
        pcall(function()
            Lighting.GlobalShadows = false
            Lighting.FogEnd = 1e6
        end)
    end
    if S.misc.low_graphics then
        pcall(function()
            settings().Rendering.QualityLevel = 1
            for _, v in ipairs(workspace:GetDescendants()) do
                if v:IsA("Decal") then v:Destroy() end
            end
        end)
    end
    if S.misc.chat_spam then
        local now = tick()
        if now - S.misc._last_spam > S.misc.chat_spam_rate then
            S.misc._last_spam = now
            pcall(function()
                ReplicatedStorage.DefaultChatSystemChatEvents.SayMessageRequest
                    :FireServer(S.misc.chat_spam_msg, "All")
            end)
        end
    end
end

-- ─────────────────────────────────────────────────────────────────────────────
-- MASTER LOOP
-- ─────────────────────────────────────────────────────────────────────────────
local function start_loop()
    if S.running then return end
    S.running = true
    local last = tick()
    S.loop_conn = RunService.RenderStepped:Connect(function()
        if not S.running then return end
        local now = tick()
        local dt = now - last
        last = now
        pcall(aim_step, dt)
        pcall(triggerbot_step)
        pcall(esp_draw)
        pcall(movement_step, dt)
        pcall(weapon_step)
        pcall(auto_step)
        pcall(misc_step)
    end)
end

local function stop_loop()
    S.running = false
    if S.loop_conn then S.loop_conn:Disconnect(); S.loop_conn = nil end
    esp_clear()
end

-- ─────────────────────────────────────────────────────────────────────────────
-- GUI
-- ─────────────────────────────────────────────────────────────────────────────
local function make_gui()
    local old = CoreGui:FindFirstChild("XEN_RIVALS_GUI")
    if old then old:Destroy() end

    local gui = Instance.new("ScreenGui")
    gui.Name = "XEN_RIVALS_GUI"
    gui.ResetOnSpawn = false
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    gui.Parent = CoreGui

    -- main frame
    local main = Instance.new("Frame")
    main.Name = "Main"
    main.Size = UDim2.new(0, 520, 0, 480)
    main.Position = UDim2.new(0.5, -260, 0.5, -240)
    main.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
    main.BorderSizePixel = 0
    main.Active = true
    main.Draggable = true
    main.Parent = gui
    Instance.new("UICorner", main).CornerRadius = UDim.new(0, 10)

    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(200, 40, 60)
    stroke.Thickness = 1.5
    stroke.Parent = main

    -- title bar
    local title = Instance.new("Frame")
    title.Size = UDim2.new(1, 0, 0, 40)
    title.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
    title.BorderSizePixel = 0
    title.Parent = main
    Instance.new("UICorner", title).CornerRadius = UDim.new(0, 10)

    local titleLabel = Instance.new("TextLabel")
    titleLabel.Size = UDim2.new(1, -90, 1, 0)
    titleLabel.Position = UDim2.new(0, 14, 0, 0)
    titleLabel.BackgroundTransparency = 1
    titleLabel.Text = "XEN RIVALS  ·  " .. VERSION
    titleLabel.TextColor3 = Color3.fromRGB(255, 80, 100)
    titleLabel.Font = Enum.Font.GothamBold
    titleLabel.TextSize = 16
    titleLabel.TextXAlignment = Enum.TextXAlignment.Left
    titleLabel.Parent = title

    local close = Instance.new("TextButton")
    close.Size = UDim2.new(0, 30, 0, 30)
    close.Position = UDim2.new(1, -38, 0, 5)
    close.BackgroundColor3 = Color3.fromRGB(180, 40, 60)
    close.Text = "X"
    close.TextColor3 = Color3.fromRGB(255, 255, 255)
    close.Font = Enum.Font.GothamBold
    close.TextSize = 16
    close.Parent = title
    Instance.new("UICorner", close).CornerRadius = UDim.new(0, 6)
    close.MouseButton1Click:Connect(function()
        gui:Destroy()
    end)

    -- minimize
    local min = Instance.new("TextButton")
    min.Size = UDim2.new(0, 30, 0, 30)
    min.Position = UDim2.new(1, -74, 0, 5)
    min.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
    min.Text = "–"
    min.TextColor3 = Color3.fromRGB(255, 255, 255)
    min.Font = Enum.Font.GothamBold
    min.TextSize = 16
    min.Parent = title
    Instance.new("UICorner", min).CornerRadius = UDim.new(0, 6)

    -- tab bar
    local tabs = Instance.new("Frame")
    tabs.Size = UDim2.new(1, 0, 0, 36)
    tabs.Position = UDim2.new(0, 0, 0, 40)
    tabs.BackgroundColor3 = Color3.fromRGB(26, 26, 32)
    tabs.BorderSizePixel = 0
    tabs.Parent = main

    local tabList = Instance.new("UIListLayout")
    tabList.FillDirection = Enum.FillDirection.Horizontal
    tabList.Padding = UDim.new(0, 4)
    tabList.Parent = tabs
    local tabPad = Instance.new("UIPadding")
    tabPad.PaddingLeft = UDim.new(0, 8)
    tabPad.PaddingTop = UDim.new(0, 4)
    tabPad.Parent = tabs

    -- content
    local content = Instance.new("Frame")
    content.Size = UDim2.new(1, -20, 1, -90)
    content.Position = UDim2.new(0, 10, 0, 84)
    content.BackgroundTransparency = 1
    content.Parent = main

    -- scrolling
    local scroll = Instance.new("ScrollingFrame")
    scroll.Size = UDim2.new(1, 0, 1, 0)
    scroll.BackgroundTransparency = 1
    scroll.BorderSizePixel = 0
    scroll.ScrollBarThickness = 4
    scroll.ScrollBarImageColor3 = Color3.fromRGB(200, 40, 60)
    scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    scroll.Parent = content

    local scrollList = Instance.new("UIListLayout")
    scrollList.Padding = UDim.new(0, 6)
    scrollList.Parent = scroll
    scrollList:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        scroll.CanvasSize = UDim2.new(0, 0, 0, scrollList.AbsoluteContentSize.Y + 10)
    end)

    -- tab container map
    local tabFrames = {}
    local tabButtons = {}

    local function set_tab(name)
        for tname, frame in pairs(tabFrames) do
            frame.Visible = (tname == name)
        end
        for tname, btn in pairs(tabButtons) do
            if tname == name then
                btn.BackgroundColor3 = Color3.fromRGB(200, 40, 60)
            else
                btn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
            end
        end
    end

    local function add_tab(name)
        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 90, 0, 28)
        btn.BackgroundColor3 = Color3.fromRGB(40, 40, 50)
        btn.Text = name
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 12
        btn.Parent = tabs
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 6)
        btn.MouseButton1Click:Connect(function() set_tab(name) end)
        tabButtons[name] = btn

        local container = Instance.new("Frame")
        container.Size = UDim2.new(1, 0, 1, 0)
        container.BackgroundTransparency = 1
        container.Parent = content

        local list = Instance.new("UIListLayout")
        list.Padding = UDim.new(0, 6)
        list.Parent = container
        container.Visible = false
        tabFrames[name] = container
        return container
    end

    -- ─── widget builders ───
    local function toggle(parent, label, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 32)
        row.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

        local lb = Instance.new("TextLabel")
        lb.Size = UDim2.new(1, -60, 1, 0)
        lb.Position = UDim2.new(0, 12, 0, 0)
        lb.BackgroundTransparency = 1
        lb.Text = label
        lb.TextColor3 = Color3.fromRGB(220, 220, 230)
        lb.Font = Enum.Font.Gotham
        lb.TextSize = 13
        lb.TextXAlignment = Enum.TextXAlignment.Left
        lb.Parent = row

        local btn = Instance.new("TextButton")
        btn.Size = UDim2.new(0, 44, 0, 20)
        btn.Position = UDim2.new(1, -54, 0, 6)
        btn.BackgroundColor3 = getter() and Color3.fromRGB(200, 40, 60) or Color3.fromRGB(50, 50, 60)
        btn.Text = getter() and "ON" or "OFF"
        btn.TextColor3 = Color3.fromRGB(255, 255, 255)
        btn.Font = Enum.Font.GothamBold
        btn.TextSize = 11
        btn.Parent = row
        Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 4)

        btn.MouseButton1Click:Connect(function()
            setter(not getter())
            btn.BackgroundColor3 = getter() and Color3.fromRGB(200, 40, 60) or Color3.fromRGB(50, 50, 60)
            btn.Text = getter() and "ON" or "OFF"
        end)
    end

    local function slider(parent, label, min, max, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 44)
        row.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

        local lb = Instance.new("TextLabel")
        lb.Size = UDim2.new(1, -12, 0, 18)
        lb.Position = UDim2.new(0, 12, 0, 2)
        lb.BackgroundTransparency = 1
        lb.Text = string.format("%s  —  %.2f", label, getter())
        lb.TextColor3 = Color3.fromRGB(220, 220, 230)
        lb.Font = Enum.Font.Gotham
        lb.TextSize = 13
        lb.TextXAlignment = Enum.TextXAlignment.Left
        lb.Parent = row

        local bar = Instance.new("Frame")
        bar.Size = UDim2.new(1, -24, 0, 8)
        bar.Position = UDim2.new(0, 12, 0, 26)
        bar.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
        bar.BorderSizePixel = 0
        bar.Parent = row
        Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 4)

        local fill = Instance.new("Frame")
        fill.Size = UDim2.new((getter() - min) / (max - min), 0, 1, 0)
        fill.BackgroundColor3 = Color3.fromRGB(200, 40, 60)
        fill.BorderSizePixel = 0
        fill.Parent = bar
        Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

        local knob = Instance.new("TextButton")
        knob.Size = UDim2.new(0, 14, 0, 14)
        knob.Position = UDim2.new((getter() - min) / (max - min), -7, 0, -3)
        knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        knob.Text = ""
        knob.Parent = bar
        Instance.new("UICorner", knob).CornerRadius = UDim.new(1, 0)

        local dragging = false
        knob.MouseButton1Down:Connect(function() dragging = true end)
        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 then dragging = false end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if dragging and input.UserInputType == Enum.UserInputType.MouseMovement then
                local rel = (input.Position.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X
                rel = math.clamp(rel, 0, 1)
                local val = min + (max - min) * rel
                setter(val)
                fill.Size = UDim2.new(rel, 0, 1, 0)
                knob.Position = UDim2.new(rel, -7, 0, -3)
                lb.Text = string.format("%s  —  %.2f", label, val)
            end
        end)
    end

    local function textbox(parent, label, getter, setter)
        local row = Instance.new("Frame")
        row.Size = UDim2.new(1, 0, 0, 32)
        row.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
        row.BorderSizePixel = 0
        row.Parent = parent
        Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)

        local lb = Instance.new("TextLabel")
        lb.Size = UDim2.new(0, 130, 1, 0)
        lb.Position = UDim2.new(0, 12, 0, 0)
        lb.BackgroundTransparency = 1
        lb.Text = label
        lb.TextColor3 = Color3.fromRGB(220, 220, 230)
        lb.Font = Enum.Font.Gotham
        lb.TextSize = 13
        lb.TextXAlignment = Enum.TextXAlignment.Left
        lb.Parent = row

        local tb = Instance.new("TextBox")
        tb.Size = UDim2.new(1, -160, 0, 22)
        tb.Position = UDim2.new(0, 148, 0, 5)
        tb.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
        tb.Text = tostring(getter() or "")
        tb.TextColor3 = Color3.fromRGB(255, 255, 255)
        tb.Font = Enum.Font.Gotham
        tb.TextSize = 12
        tb.ClearTextOnFocus = false
        tb.Parent = row
        Instance.new("UICorner", tb).CornerRadius = UDim.new(0, 4)

        tb.FocusLost:Connect(function()
            setter(tb.Text)
        end)
    end

    -- ─── tabs ───
    local aimTab = add_tab("Aimbot")
    toggle(aimTab, "Aimbot enabled", function() return S.aimbot.enabled end, function(v) S.aimbot.enabled = v end)
    toggle(aimTab, "Silent aim", function() return S.aimbot.silent end, function(v) S.aimbot.silent = v end)
    toggle(aimTab, "Triggerbot", function() return S.aimbot.triggerbot end, function(v) S.aimbot.triggerbot = v end)
    toggle(aimTab, "Team check", function() return S.aimbot.team_check end, function(v) S.aimbot.team_check = v end)
    toggle(aimTab, "Visible only", function() return S.aimbot.visible_only end, function(v) S.aimbot.visible_only = v end)
    toggle(aimTab, "Anti-aim (block)", function() return S.aimbot.anti_aim end, function(v) S.aimbot.anti_aim = v end)
    slider(aimTab, "FOV", 10, 400, function() return S.aimbot.fov end, function(v) S.aimbot.fov = v end)
    slider(aimTab, "Smooth", 0.01, 1.0, function() return S.aimbot.smooth end, function(v) S.aimbot.smooth = v end)
    slider(aimTab, "Prediction", 0, 0.5, function() return S.aimbot.prediction end, function(v) S.aimbot.prediction = v end)
    slider(aimTab, "Trigger FOV", 5, 120, function() return S.aimbot.trigger_fov end, function(v) S.aimbot.trigger_fov = v end)
    textbox(aimTab, "Trigger key", function() return S.aimbot.trigger_key end, function(v) S.aimbot.trigger_key = v:upper() end)
    textbox(aimTab, "Hitbox (Head/Torso)", function() return S.aimbot.hitbox end, function(v)
        if v == "Head" or v == "Torso" then S.aimbot.hitbox = v end
    end)

    local espTab = add_tab("ESP")
    toggle(espTab, "ESP enabled", function() return S.esp.enabled end, function(v) S.esp.enabled = v end)
    toggle(espTab, "Boxes", function() return S.esp.boxes end, function(v) S.esp.boxes = v end)
    toggle(espTab, "Names", function() return S.esp.names end, function(v) S.esp.names = v end)
    toggle(espTab, "Health bars", function() return S.esp.health end, function(v) S.esp.health = v end)
    toggle(espTab, "Distance", function() return S.esp.distance end, function(v) S.esp.distance = v end)
    toggle(espTab, "Tracers", function() return S.esp.tracers end, function(v) S.esp.tracers = v end)
    toggle(espTab, "Snaplines", function() return S.esp.snaplines end, function(v) S.esp.snaplines = v end)
    toggle(espTab, "Head dot", function() return S.esp.head_dot end, function(v) S.esp.head_dot = v end)
    toggle(espTab, "Weapon name", function() return S.esp.weapon_name end, function(v) S.esp.weapon_name = v end)
    toggle(espTab, "Chams", function() return S.esp.chams end, function(v) S.esp.chams = v end)
    toggle(espTab, "Team check", function() return S.esp.team_check end, function(v) S.esp.team_check = v end)
    toggle(espTab, "Visible only", function() return S.esp.visible_only end, function(v) S.esp.visible_only = v end)
    toggle(espTab, "FOV circle", function() return S.esp.fov_circle end, function(v) S.esp.fov_circle = v end)
    toggle(espTab, "Crosshair", function() return S.esp.crosshair end, function(v) S.esp.crosshair = v end)
    toggle(espTab, "Radar", function() return S.esp.radar end, function(v) S.esp.radar = v end)
    slider(espTab, "Max dist", 100, 5000, function() return S.esp.max_dist end, function(v) S.esp.max_dist = v end)
    slider(espTab, "Radar range", 100, 2000, function() return S.esp.radar_range end, function(v) S.esp.radar_range = v end)

    local moveTab = add_tab("Movement")
    toggle(moveTab, "Speed hack", function() return S.movement.speed_enabled end, function(v) S.movement.speed_enabled = v end)
    slider(moveTab, "Speed", 16, 200, function() return S.movement.speed end, function(v) S.movement.speed = v end)
    slider(moveTab, "Speed mult", 1, 5, function() return S.movement.speed_mult end, function(v) S.movement.speed_mult = v end)
    toggle(moveTab, "Jump power", function() return S.movement.jump_enabled end, function(v) S.movement.jump_enabled = v end)
    slider(moveTab, "Jump power", 50, 500, function() return S.movement.jump end, function(v) S.movement.jump = v end)
    toggle(moveTab, "Fly", function() return S.movement.fly end, function(v) S.movement.fly = v end)
    toggle(moveTab, "Noclip", function() return S.movement.noclip end, function(v) S.movement.noclip = v end)
    toggle(moveTab, "Infinite jump", function() return S.movement.infinite_jump end, function(v) S.movement.infinite_jump = v end)
    toggle(moveTab, "Bunnyhop", function() return S.movement.bunnyhop end, function(v) S.movement.bunnyhop = v end)
    toggle(moveTab, "High jump", function() return S.movement.high_jump end, function(v) S.movement.high_jump = v end)
    toggle(moveTab, "Anti-fling", function() return S.movement.anti_fling end, function(v) S.movement.anti_fling = v end)
    toggle(moveTab, "Anti-void", function() return S.movement.anti_void end, function(v) S.movement.anti_void = v end)
    toggle(moveTab, "Dash", function() return S.movement.dash_enabled end, function(v) S.movement.dash_enabled = v end)
    textbox(moveTab, "Dash key", function() return S.movement.dash_key end, function(v) S.movement.dash_key = v:upper() end)

    local wpnTab = add_tab("Weapon")
    toggle(wpnTab, "No recoil", function() return S.weapon.no_recoil end, function(v) S.weapon.no_recoil = v end)
    toggle(wpnTab, "No spread", function() return S.weapon.no_spread end, function(v) S.weapon.no_spread = v end)
    toggle(wpnTab, "Rapid fire", function() return S.weapon.rapid_fire end, function(v) S.weapon.rapid_fire = v end)
    toggle(wpnTab, "Instant reload", function() return S.weapon.instant_reload end, function(v) S.weapon.instant_reload = v end)
    toggle(wpnTab, "Infinite ammo", function() return S.weapon.infinite_ammo end, function(v) S.weapon.infinite_ammo = v end)
    toggle(wpnTab, "Auto reload", function() return S.weapon.auto_reload end, function(v) S.weapon.auto_reload = v end)
    toggle(wpnTab, "Auto fire", function() return S.weapon.auto_fire end, function(v) S.weapon.auto_fire = v end)
    toggle(wpnTab, "No sway", function() return S.weapon.no_sway end, function(v) S.weapon.no_sway = v end)
    toggle(wpnTab, "Melee aim-assist", function() return S.weapon.aim_assist_melee end, function(v) S.weapon.aim_assist_melee = v end)
    toggle(wpnTab, "Fast melee", function() return S.weapon.fast_melee end, function(v) S.weapon.fast_melee = v end)
    slider(wpnTab, "Damage mult", 1, 10, function() return S.weapon.damage_mult end, function(v) S.weapon.damage_mult = v end)

    local autoTab = add_tab("Auto")
    toggle(autoTab, "Auto queue", function() return S.auto.auto_queue end, function(v) S.auto.auto_queue = v end)
    toggle(autoTab, "Auto win", function() return S.auto.auto_win end, function(v) S.auto.auto_win = v end)
    toggle(autoTab, "Auto redeploy", function() return S.auto.auto_redeploy end, function(v) S.auto.auto_redeploy = v end)
    toggle(autoTab, "Auto buy weapon", function() return S.auto.auto_buy_weapon end, function(v) S.auto.auto_buy_weapon = v end)
    textbox(autoTab, "Weapon ID", function() return S.auto.auto_buy_weapon_id or "" end, function(v) S.auto.auto_buy_weapon_id = v ~= "" and v or nil end)
    toggle(autoTab, "Auto buy armor", function() return S.auto.auto_buy_armor end, function(v) S.auto.auto_buy_armor = v end)
    toggle(autoTab, "Auto buy ammo", function() return S.auto.auto_buy_ammo end, function(v) S.auto.auto_buy_ammo = v end)
    toggle(autoTab, "Auto ability", function() return S.auto.auto_ability end, function(v) S.auto.auto_ability = v end)
    textbox(autoTab, "Ability key", function() return S.auto.auto_ability_key end, function(v) S.auto.auto_ability_key = v:upper() end)
    toggle(autoTab, "Auto heal", function() return S.auto.auto_heal end, function(v) S.auto.auto_heal = v end)
    slider(autoTab, "Heal thresh", 10, 100, function() return S.auto.auto_heal_thresh end, function(v) S.auto.auto_heal_thresh = v end)
    toggle(autoTab, "Auto revive", function() return S.auto.auto_revive end, function(v) S.auto.auto_revive = v end)
    toggle(autoTab, "Kill aura", function() return S.auto.kill_aura end, function(v) S.auto.kill_aura = v end)
    slider(autoTab, "Kill aura range", 5, 200, function() return S.auto.kill_aura_range end, function(v) S.auto.kill_aura_range = v end)
    toggle(autoTab, "Kill all in range", function() return S.auto.kill_all end, function(v) S.auto.kill_all = v end)
    slider(autoTab, "Kill-all range", 50, 1000, function() return S.auto.kill_all_range end, function(v) S.auto.kill_all_range = v end)
    toggle(autoTab, "Team-kill", function() return S.auto.teamkill end, function(v) S.auto.teamkill = v end)

    local miscTab = add_tab("Misc")
    toggle(miscTab, "Infinite health", function() return S.misc.infinite_health end, function(v) S.misc.infinite_health = v end)
    toggle(miscTab, "Anti-AFK", function() return S.misc.anti_afk end, function(v) S.misc.anti_afk = v end)
    toggle(miscTab, "Third person", function() return S.misc.third_person end, function(v) S.misc.third_person = v end)
    toggle(miscTab, "FPS boost", function() return S.misc.fps_boost end, function(v) S.misc.fps_boost = v end)
    toggle(miscTab, "Low graphics", function() return S.misc.low_graphics end, function(v) S.misc.low_graphics = v end)
    toggle(miscTab, "Chat spam", function() return S.misc.chat_spam end, function(v) S.misc.chat_spam = v end)
    textbox(miscTab, "Spam message", function() return S.misc.chat_spam_msg end, function(v) S.misc.chat_spam_msg = v end)
    slider(miscTab, "Spam rate (s)", 0.5, 10, function() return S.misc.chat_spam_rate end, function(v) S.misc.chat_spam_rate = v end)
    textbox(miscTab, "Name spoof", function() return S.misc.name_spoof or "" end, function(v) S.misc.name_spoof = v ~= "" and v or nil end)

    set_tab("Aimbot")
    return gui
end

-- ─────────────────────────────────────────────────────────────────────────────
-- BOOT
-- ─────────────────────────────────────────────────────────────────────────────
local function boot()
    make_gui()
    start_loop()

    -- watermark
    local wm = Instance.new("TextLabel")
    wm.Name = "XEN_WM"
    wm.Size = UDim2.new(0, 220, 0, 24)
    wm.Position = UDim2.new(0, 10, 0, 10)
    wm.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
    wm.BackgroundTransparency = 0.3
    wm.Text = "  XEN RIVALS · " .. VERSION
    wm.TextColor3 = Color3.fromRGB(255, 80, 100)
    wm.Font = Enum.Font.GothamBold
    wm.TextSize = 12
    wm.TextXAlignment = Enum.TextXAlignment.Left
    wm.Parent = CoreGui
    Instance.new("UICorner", wm).CornerRadius = UDim.new(0, 4)

    print("[XEN RIVALS] loaded — " .. VERSION)
end

boot()

return S
