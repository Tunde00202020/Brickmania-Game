-- BrickMania - Solar2D
-- Multi-ball shooter with numbered bricks, aim and fire style

local W, H = display.contentWidth, display.contentHeight

-- Colors
local CLR = {
    bg       = {0.17, 0.05, 0.35},
    bg2      = {0.13, 0.03, 0.28},
    launcher = {0.95, 0.55, 0.05},
    ball     = {1.00, 1.00, 1.00},
    aim_line = {1.00, 1.00, 1.00},
    bricks = {
        {0.95, 0.40, 0.05},  -- orange
        {0.85, 0.15, 0.15},  -- red
        {0.20, 0.60, 0.95},  -- blue
        {0.20, 0.85, 0.40},  -- green
        {0.80, 0.20, 0.90},  -- purple
        {0.95, 0.85, 0.10},  -- yellow
        {0.95, 0.30, 0.60},  -- pink
    },
    star     = {0.95, 0.85, 0.10},
    extra_ball = {0.20, 0.95, 0.60},
    ui_text  = {1.00, 1.00, 1.00},
    gold     = {1.00, 0.85, 0.20},
    red      = {0.95, 0.25, 0.25},
    green    = {0.20, 0.95, 0.40},
}

-- Game constants
local COLS        = 7
local ROWS_VIS    = 9
local CELL        = math.floor(W / COLS)  -- cell size
local GRID_TOP    = 80
local GRID_BOTTOM = GRID_TOP + ROWS_VIS * CELL
local BALL_R      = 7
local BALL_SPEED  = 600
local LAUNCH_Y    = H - 80
local LAUNCH_DELAY= 0.08   -- seconds between each ball launch
local AIM_DOTS    = 18

-- State
local state       -- "aiming" / "shooting" / "dropping" / "gameover"
local score, best, roundNum, ballCount
local balls, bricks, pickups
local launchX     -- where balls launch from (can move)
local aimAngle    -- current aim angle in radians
local pendingLaunches  -- how many balls still to fire
local launchTimer
local activeBalls      -- balls currently moving
local groups = {}
local touchStartX, touchStartY, touchEndX, touchEndY
local aimVisible = false
local aimDots = {}
local returnX   -- x where balls land (for next launch)

-- Save/load
local function saveBest(s)
    local path = system.pathForFile("brickmania_best.txt", system.DocumentsDirectory)
    local f = io.open(path, "w")
    if f then f:write(tostring(s)); f:close() end
end

local function loadBest()
    local path = system.pathForFile("brickmania_best.txt", system.DocumentsDirectory)
    local f = io.open(path, "r")
    if f then local v = tonumber(f:read("*n")) or 0; f:close(); return v end
    return 0
end

-- Helpers
local function makeCircle(g, x, y, r, cr, cg, cb, a)
    local c = display.newCircle(g, x, y, r)
    c:setFillColor(cr, cg, cb, a or 1)
    return c
end

local function cleanUp()
    Runtime:removeEventListener("touch", onTouch)
    Runtime:removeEventListener("enterFrame", onEnterFrame)
    for k, g in pairs(groups) do
        if g then g:removeSelf() end
        groups[k] = nil
    end
    balls = {}; bricks = {}; pickups = {}
    activeBalls = {}
    aimDots = {}
    pendingLaunches = 0
    if launchTimer then timer.cancel(launchTimer); launchTimer = nil end
end

-- Grid helpers
local function colToX(col) return (col-0.5) * CELL end
local function rowToY(row) return GRID_TOP + (row-0.5) * CELL end

-- Generate a new row of bricks at the top
local function generateRow()
    -- Place 2-5 bricks randomly in the row
    local row = {}
    local count = math.random(2, 5)
    local cols = {}
    for c = 1, COLS do cols[#cols+1] = c end
    -- Shuffle
    for i = #cols, 2, -1 do
        local j = math.random(i)
        cols[i], cols[j] = cols[j], cols[i]
    end
    -- Place bricks
    for i = 1, count do
        local col = cols[i]
        local hp = math.max(1, roundNum + math.random(-1, 2))
        local colorIdx = math.random(#CLR.bricks)
        row[col] = {hp=hp, maxhp=hp, colorIdx=colorIdx}
    end
    -- Place 0-1 pickup (star or extra ball)
    if math.random() < 0.35 then
        local pcol = cols[count+1] or cols[math.random(#cols)]
        if not row[pcol] then
            row[pcol] = {pickup = math.random() < 0.6 and "star" or "extraball"}
        end
    end
    return row
end

-- Draw all bricks from data
local function drawBricks()
    if groups.bricks then groups.bricks:removeSelf() end
    groups.bricks = display.newGroup()
    groups.game:insert(groups.bricks)

    for _, br in ipairs(bricks) do
        if not br.removed then
            local x = colToX(br.col)
            local y = rowToY(br.row)
            local sz = CELL - 6

            if br.pickup then
                if br.pickup == "star" then
                    local star = display.newCircle(groups.bricks, x, y, CELL*0.28)
                    star:setFillColor(CLR.star[1], CLR.star[2], CLR.star[3])
                    star.strokeWidth = 2
                    star:setStrokeColor(1,1,1,0.5)
                    -- Star points using polygon
                    local pts = {}
                    for i=0,4 do
                        local a1 = math.rad(i*72 - 90)
                        local a2 = math.rad(i*72 + 36 - 90)
                        pts[#pts+1] = math.cos(a1)*(CELL*0.28)
                        pts[#pts+1] = math.sin(a1)*(CELL*0.28)
                        pts[#pts+1] = math.cos(a2)*(CELL*0.13)
                        pts[#pts+1] = math.sin(a2)*(CELL*0.13)
                    end
                    local starShape = display.newPolygon(groups.bricks, x, y, pts)
                    starShape:setFillColor(CLR.star[1], CLR.star[2], CLR.star[3])
                    br.dispObj = starShape
                elseif br.pickup == "extraball" then
                    local eb = display.newCircle(groups.bricks, x, y, CELL*0.28)
                    eb:setFillColor(CLR.extra_ball[1], CLR.extra_ball[2], CLR.extra_ball[3])
                    eb.strokeWidth = 3
                    eb:setStrokeColor(1,1,1,0.6)
                    br.dispObj = eb
                end
            else
                -- Brick square
                local c = CLR.bricks[br.colorIdx]
                -- HP-based darkness
                local fade = 0.5 + 0.5 * (br.hp / br.maxhp)
                local rect = display.newRoundedRect(groups.bricks, x, y, sz, sz, 6)
                rect:setFillColor(c[1]*fade, c[2]*fade, c[3]*fade)
                rect.strokeWidth = 2
                rect:setStrokeColor(c[1], c[2], c[3])
                -- HP label
                local lbl = display.newText({
                    parent = groups.bricks,
                    text = tostring(br.hp),
                    x = x, y = y,
                    fontSize = sz > 30 and 16 or 12,
                    font = native.systemFontBold,
                })
                lbl:setFillColor(1,1,1)
                br.dispObj = rect
                br.lblObj = lbl
            end
            br.x = x; br.y = y
        end
    end
end

-- Push all bricks down one row, add new row at top
local function pushBricksDown()
    for _, br in ipairs(bricks) do
        br.row = br.row + 1
        if br.row > ROWS_VIS and not br.pickup then
            -- Brick reached bottom = game over
            state = "gameover"
        end
    end
    -- Add new row at top (row 1)
    local newRow = generateRow()
    for col, data in pairs(newRow) do
        if data.pickup then
            bricks[#bricks+1] = {col=col, row=1, pickup=data.pickup}
        else
            bricks[#bricks+1] = {col=col, row=1, hp=data.hp, maxhp=data.maxhp, colorIdx=data.colorIdx}
        end
    end
    drawBricks()
end

-- UI labels
local scoreLabel, bestLabel, roundLabel, ballCountLabel
local launcherObj, launcherBase

local function buildUI()
    if groups.ui then groups.ui:removeSelf() end
    groups.ui = display.newGroup()

    -- Top bar
    local bar = display.newRect(groups.ui, W/2, 40, W, 80)
    bar:setFillColor(0.10, 0.03, 0.22)

    scoreLabel = display.newText({parent=groups.ui, text="0",
        x=W/2, y=30, fontSize=24, font=native.systemFontBold})
    scoreLabel:setFillColor(1,1,1)

    local sl = display.newText({parent=groups.ui, text="SCORE",
        x=W/2, y=52, fontSize=11})
    sl:setFillColor(0.6,0.6,0.7)

    roundLabel = display.newText({parent=groups.ui, text="Round 1",
        x=60, y=38, fontSize=14, font=native.systemFontBold})
    roundLabel:setFillColor(CLR.gold[1], CLR.gold[2], CLR.gold[3])

    bestLabel = display.newText({parent=groups.ui, text="Best:"..tostring(best),
        x=W-60, y=38, fontSize=13})
    bestLabel:setFillColor(0.6,0.6,0.7)

    -- Bottom area
    local bottomBar = display.newRect(groups.ui, W/2, H-30, W, 60)
    bottomBar:setFillColor(0.10, 0.03, 0.22)

    ballCountLabel = display.newText({parent=groups.ui,
        text="x"..tostring(ballCount),
        x=launchX+18, y=LAUNCH_Y+2,
        fontSize=14, font=native.systemFontBold})
    ballCountLabel:setFillColor(1,1,1)
end

local function updateUI()
    if scoreLabel then scoreLabel.text = tostring(score) end
    if bestLabel  then bestLabel.text  = "Best:"..tostring(best) end
    if roundLabel then roundLabel.text = "Round "..tostring(roundNum) end
    if ballCountLabel then
        ballCountLabel.text = "x"..tostring(ballCount)
        ballCountLabel.x = launchX + 18
    end
end

local function drawLauncher()
    if launcherObj then launcherObj:removeSelf() end
    if launcherBase then launcherBase:removeSelf() end
    -- Base bar
    launcherBase = display.newRect(groups.game, launchX, LAUNCH_Y+10, 40, 8)
    launcherBase:setFillColor(CLR.launcher[1], CLR.launcher[2], CLR.launcher[3])
    launcherBase.strokeWidth = 1
    launcherBase:setStrokeColor(1,0.8,0.3)
    -- Ball on launcher
    launcherObj = display.newCircle(groups.game, launchX, LAUNCH_Y, BALL_R+2)
    launcherObj:setFillColor(CLR.ball[1], CLR.ball[2], CLR.ball[3])
    launcherObj.strokeWidth = 2
    launcherObj:setStrokeColor(0.8,0.8,1)
end

-- Aim dot trail
local function drawAimDots(ax, ay, vx, vy)
    -- Clear old dots
    for _, d in ipairs(aimDots) do if d then d:removeSelf() end end
    aimDots = {}
    if not aimVisible then return end

    local x, y = ax, ay
    local dvx, dvy = vx, vy
    local step = 12
    local bounces = 0

    for i = 1, AIM_DOTS do
        -- Advance
        x = x + dvx * step / BALL_SPEED
        y = y + dvy * step / BALL_SPEED

        -- Wall bounce
        if x - BALL_R < 0 then x = BALL_R; dvx = math.abs(dvx)
        elseif x + BALL_R > W then x = W-BALL_R; dvx = -math.abs(dvx) end
        if y - BALL_R < GRID_TOP then y = GRID_TOP+BALL_R; dvy = math.abs(dvy) end

        if y > LAUNCH_Y then break end

        local alpha = 0.7 - (i / AIM_DOTS) * 0.6
        local sz = (i % 3 == 0) and 4 or 2
        local dot = display.newCircle(groups.game, x, y, sz)
        dot:setFillColor(1, 1, 1, alpha)
        aimDots[#aimDots+1] = dot
    end
end

-- Launch balls
local function launchBalls(vx, vy)
    state = "shooting"
    pendingLaunches = ballCount
    activeBalls = {}

    -- Clear aim dots
    for _, d in ipairs(aimDots) do if d then d:removeSelf() end end
    aimDots = {}

    local launched = 0
    launchTimer = timer.performWithDelay(LAUNCH_DELAY * 1000, function()
        if launched >= ballCount then
            if launchTimer then timer.cancel(launchTimer); launchTimer = nil end
            return
        end
        launched = launched + 1
        local b = {
            obj = display.newCircle(groups.game, launchX, LAUNCH_Y, BALL_R),
            vx = vx, vy = vy,
            active = true,
            landed = false,
        }
        b.obj:setFillColor(CLR.ball[1], CLR.ball[2], CLR.ball[3])
        b.obj.strokeWidth = 2
        b.obj:setStrokeColor(0.7,0.7,1)
        activeBalls[#activeBalls+1] = b
    end, ballCount)
end

-- Check if ball hits a brick
local function checkBrickCollision(b)
    for _, br in ipairs(bricks) do
        if not br.removed and not br.pickup then
            local bx, by = br.x, br.y
            local half = (CELL-6)/2
            if b.obj.x > bx-half-BALL_R and b.obj.x < bx+half+BALL_R and
               b.obj.y > by-half-BALL_R and b.obj.y < by+half+BALL_R then
                -- Hit! determine bounce side
                local dx = b.obj.x - bx
                local dy = b.obj.y - by
                if math.abs(dx) > math.abs(dy) then
                    b.vx = -b.vx
                    b.obj.x = bx + (dx > 0 and half+BALL_R+1 or -half-BALL_R-1)
                else
                    b.vy = -b.vy
                    b.obj.y = by + (dy > 0 and half+BALL_R+1 or -half-BALL_R-1)
                end
                br.hp = br.hp - 1
                score = score + 1
                if score > best then best = score; saveBest(best) end
                if br.hp <= 0 then
                    br.removed = true
                    drawBricks()
                end
                updateUI()
                return true
            end
        end
    end
    return false
end

-- Check pickup collision
local function checkPickups(b)
    for _, br in ipairs(bricks) do
        if not br.removed and br.pickup then
            local dist = math.sqrt((b.obj.x-br.x)^2 + (b.obj.y-br.y)^2)
            if dist < BALL_R + CELL*0.28 then
                if br.pickup == "star" then
                    score = score + 10
                    if score > best then best = score; saveBest(best) end
                elseif br.pickup == "extraball" then
                    ballCount = ballCount + 1
                end
                br.removed = true
                drawBricks()
                updateUI()
            end
        end
    end
end

function onEnterFrame(event)
    if state ~= "shooting" then return end

    local dt = 1/60
    local allLanded = true

    for i = #activeBalls, 1, -1 do
        local b = activeBalls[i]
        if b.active and b.obj then
            allLanded = false
            b.obj.x = b.obj.x + b.vx * dt
            b.obj.y = b.obj.y + b.vy * dt

            -- Wall bounce
            if b.obj.x - BALL_R < 0 then
                b.obj.x = BALL_R; b.vx = math.abs(b.vx)
            elseif b.obj.x + BALL_R > W then
                b.obj.x = W-BALL_R; b.vx = -math.abs(b.vx)
            end
            -- Ceiling bounce
            if b.obj.y - BALL_R < GRID_TOP then
                b.obj.y = GRID_TOP+BALL_R; b.vy = math.abs(b.vy)
            end

            -- Brick collision
            checkBrickCollision(b)
            checkPickups(b)

            -- Ball reaches bottom
            if b.obj.y >= LAUNCH_Y then
                -- First ball to land sets next launch X
                if not returnX then
                    returnX = math.max(BALL_R+2, math.min(W-BALL_R-2, b.obj.x))
                end
                b.obj:removeSelf(); b.obj = nil
                b.active = false
                table.remove(activeBalls, i)
            end
        end
    end

    -- Check if all balls done AND no more pending
    if #activeBalls == 0 and (launchTimer == nil or launched >= ballCount) then
        -- Round over
        if returnX then launchX = returnX end
        returnX = nil
        roundNum = roundNum + 1
        -- Remove remaining pickups from bottom row
        for i = #bricks, 1, -1 do
            if bricks[i].row >= ROWS_VIS and bricks[i].pickup then
                bricks[i].removed = true
            end
        end
        -- Check game over: any brick at bottom row
        local gameOver = false
        for _, br in ipairs(bricks) do
            if not br.removed and not br.pickup and br.row >= ROWS_VIS then
                gameOver = true; break
            end
        end
        if gameOver then
            state = "gameover"
            showGameOver()
            return
        end
        -- Push bricks down and add new row
        pushBricksDown()
        -- Remove marked bricks
        for i = #bricks, 1, -1 do
            if bricks[i].removed then table.remove(bricks, i) end
        end
        drawBricks()
        drawLauncher()
        updateUI()
        state = "aiming"
    end
end

-- Touch to aim and shoot
function onTouch(event)
    if state ~= "aiming" then return end

    if event.phase == "began" then
        touchStartX = event.x
        touchStartY = event.y
        aimVisible = true

    elseif event.phase == "moved" then
        aimVisible = true
        local dx = event.x - launchX
        local dy = event.y - LAUNCH_Y
        -- Only allow upward shots
        if dy >= -20 then
            for _, d in ipairs(aimDots) do if d then d:removeSelf() end end
            aimDots = {}
            return
        end
        local len = math.sqrt(dx*dx + dy*dy)
        local vx = dx/len * BALL_SPEED
        local vy = dy/len * BALL_SPEED
        drawAimDots(launchX, LAUNCH_Y, vx, vy)

    elseif event.phase == "ended" then
        aimVisible = false
        local dx = event.x - launchX
        local dy = event.y - LAUNCH_Y
        if dy >= -20 then return end  -- must shoot upward
        local len = math.sqrt(dx*dx + dy*dy)
        local vx = dx/len * BALL_SPEED
        local vy = dy/len * BALL_SPEED
        -- Clamp angle so ball doesn't go too horizontal
        local minAngle = math.rad(15)
        local ang = math.atan2(-vy, math.abs(vx))
        if ang < minAngle then
            vy = -math.abs(vx) * math.tan(minAngle)
            local newLen = math.sqrt(vx*vx + vy*vy)
            vx = vx/newLen * BALL_SPEED
            vy = vy/newLen * BALL_SPEED
        end
        launchBalls(vx, vy)
    end
    return true
end

function showGameOver()
    if groups.overlay then groups.overlay:removeSelf() end
    groups.overlay = display.newGroup()
    local g = groups.overlay
    local bg = display.newRect(g, W/2, H/2, W, H)
    bg:setFillColor(0,0,0,0.75)
    local card = display.newRoundedRect(g, W/2, H/2, 300, 220, 14)
    card:setFillColor(0.13, 0.04, 0.28)
    card.strokeWidth = 2
    card:setStrokeColor(CLR.launcher[1], CLR.launcher[2], CLR.launcher[3])
    local t1 = display.newText({parent=g, text="GAME OVER", x=W/2, y=H/2-65, fontSize=30, font=native.systemFontBold})
    t1:setFillColor(CLR.red[1], CLR.red[2], CLR.red[3])
    local t2 = display.newText({parent=g, text="Round "..tostring(roundNum), x=W/2, y=H/2-20, fontSize=18})
    t2:setFillColor(CLR.gold[1], CLR.gold[2], CLR.gold[3])
    local t3 = display.newText({parent=g, text="Score: "..tostring(score), x=W/2, y=H/2+15, fontSize=18})
    t3:setFillColor(1,1,1)
    local t4 = display.newText({parent=g, text="Best: "..tostring(best), x=W/2, y=H/2+45, fontSize=16})
    t4:setFillColor(CLR.gold[1], CLR.gold[2], CLR.gold[3])
    local t5 = display.newText({parent=g, text="Tap to play again", x=W/2, y=H/2+90, fontSize=14})
    t5:setFillColor(0.7,0.7,0.8)
    bg:addEventListener("tap", function() startGame() end)
    card:addEventListener("tap", function() startGame() end)
end

function startGame()
    cleanUp()
    balls = {}; bricks = {}; pickups = {}
    activeBalls = {}; aimDots = {}
    score = 0; roundNum = 1; ballCount = 3
    launchX = W/2; returnX = nil
    pendingLaunches = 0
    ROWS_VIS = 9

    groups.game = display.newGroup()

    -- Background gradient feel
    local bg1 = display.newRect(groups.game, W/2, H/2, W, H)
    bg1:setFillColor(CLR.bg[1], CLR.bg[2], CLR.bg[3])
    local bg2 = display.newRect(groups.game, W/2, H*0.3, W, H*0.6)
    bg2:setFillColor(CLR.bg2[1], CLR.bg2[2], CLR.bg2[3], 0.5)

    -- Grid lines (faint)
    for c = 0, COLS do
        local line = display.newRect(groups.game, c*CELL, GRID_TOP + ROWS_VIS*CELL/2, 1, ROWS_VIS*CELL)
        line:setFillColor(1,1,1,0.04)
    end
    for r = 0, ROWS_VIS do
        local line = display.newRect(groups.game, W/2, GRID_TOP + r*CELL, W, 1)
        line:setFillColor(1,1,1,0.04)
    end

    -- Bottom line
    local bottomLine = display.newRect(groups.game, W/2, LAUNCH_Y+14, W, 3)
    bottomLine:setFillColor(CLR.launcher[1], CLR.launcher[2], CLR.launcher[3])

    groups.bricks = display.newGroup()
    groups.game:insert(groups.bricks)

    -- Generate first 3 rows
    for r = 1, 3 do
        local row = generateRow()
        for col, data in pairs(row) do
            if data.pickup then
                bricks[#bricks+1] = {col=col, row=r, pickup=data.pickup}
            else
                bricks[#bricks+1] = {col=col, row=r, hp=data.hp, maxhp=data.maxhp, colorIdx=data.colorIdx}
            end
        end
    end
    drawBricks()
    drawLauncher()
    buildUI()
    updateUI()

    state = "aiming"
    Runtime:addEventListener("touch", onTouch)
    Runtime:addEventListener("enterFrame", onEnterFrame)
end

function showMenu()
    state = "menu"
    if groups.overlay then groups.overlay:removeSelf() end
    groups.overlay = display.newGroup()
    local g = groups.overlay
    local bg = display.newRect(g, W/2, H/2, W, H)
    bg:setFillColor(CLR.bg[1], CLR.bg[2], CLR.bg[3])
    local t1 = display.newText({parent=g, text="BRICKMANIA", x=W/2, y=H/2-120, fontSize=36, font=native.systemFontBold})
    t1:setFillColor(CLR.launcher[1], CLR.launcher[2], CLR.launcher[3])
    -- Demo bricks
    local colors = CLR.bricks
    for i = 1, 4 do
        for j = 1, 4 do
            if math.random() > 0.3 then
                local bx = W/2 - 90 + (i-1)*46
                local by = H/2 - 60 + (j-1)*28
                local c = colors[math.random(#colors)]
                local r = display.newRoundedRect(g, bx, by, 40, 22, 4)
                r:setFillColor(c[1], c[2], c[3])
                r.strokeWidth = 1
                r:setStrokeColor(c[1]+0.2, c[2]+0.2, c[3]+0.2)
                local n = display.newText({parent=g, text=tostring(math.random(1,10)), x=bx, y=by, fontSize=11, font=native.systemFontBold})
                n:setFillColor(1,1,1)
            end
        end
    end
    local t2 = display.newText({parent=g, text="Best: "..tostring(best), x=W/2, y=H/2+50, fontSize=18})
    t2:setFillColor(CLR.gold[1], CLR.gold[2], CLR.gold[3])
    local t3 = display.newText({parent=g, text="Drag to aim, release to shoot", x=W/2, y=H/2+90, fontSize=14})
    t3:setFillColor(0.7,0.7,0.8)
    local t4 = display.newText({parent=g, text="TAP TO PLAY", x=W/2, y=H/2+130, fontSize=18, font=native.systemFontBold})
    t4:setFillColor(CLR.green[1], CLR.green[2], CLR.green[3])
    bg:addEventListener("tap", function() startGame() end)
end

-- Boot
best = loadBest()
display.setStatusBar(display.HiddenStatusBar)
showMenu()
