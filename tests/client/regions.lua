-- The fake client's frames', textures' and font strings' methods: layout, focus, mouse, model scenes, animations.
-- Loaded by tests/wow.lua (see its header), in the environment of the test's client.

local world, client = ...

-- Frames and textures ----------------------------------------------------------

local Region = {}
Region.__index = Region

local function NoOp() end
-- Cosmetic methods: nothing a test needs to observe.
for _, name in ipairs({
    "SetAllPoints",
    "LockHighlight",
    "UnlockHighlight",
    "RegisterForDrag",
    "SetHighlightTexture",
    "SetHighlightAtlas",
    "SetToplevel",
    "SetHorizTile",
    "SetVertTile",
    "SetRotation",
    "SetNormalTexture",
    "SetPushedTexture",
    "SetDisabledTexture",
    "SetClampedToScreen",
    "SetAutoFocus",
    "SetTextInsets",
    "SetNumeric",
    "SetBlendMode",
    "SetIgnoreParentAlpha",
    "SetWordWrap",
    "SetFontObject",
}) do
    Region[name] = NoOp
end

-- Scroll frames: their child and vertical offset, the range how far the
-- child runs past the frame's bottom.
function Region:SetScrollChild(child)
    self.scrollChild = child
end

function Region:SetVerticalScroll(offset)
    self.verticalScroll = offset
end

function Region:GetVerticalScroll()
    return self.verticalScroll or 0
end

function Region:GetVerticalScrollRange()
    if not self.scrollChild then
        return 0
    end
    return math.max(0, self.scrollChild:GetHeight() - self:GetHeight())
end

local function NewRegion(fields)
    fields.shown = true
    fields.events = {}
    fields.scripts = {}
    fields.hooks = {}
    return setmetatable(fields, Region)
end

-- Runs a script handler, then its hooks, like the client.
function Region:RunScript(name, ...)
    if self.scripts[name] then
        self.scripts[name](self, ...)
    end
    for _, hook in ipairs(self.hooks[name] or {}) do
        hook(self, ...)
    end
end

function Region:HookScript(name, hook)
    self.hooks[name] = self.hooks[name] or {}
    table.insert(self.hooks[name], hook)
end

function Region:SetParent(parent)
    self.parent = parent
end

-- A texture or font string's parent: the frame that created it.
function Region:GetParent()
    return self.parent or self.owner
end

-- A frame whose template sets all its points on its parent (setAllPoints:
-- NineSlicePanelTemplate) covers it until ClearAllPoints: the client ignores
-- a size given to it.
local SIZED_ON_PARENT = "sized, but its template sets all its points on its parent"

function Region:SetWidth(width)
    assert(not self.allPointsOnParent, SIZED_ON_PARENT)
    self.width = width
end

function Region:SetHeight(height)
    assert(not self.allPointsOnParent, SIZED_ON_PARENT)
    self.height = height
end

-- A path the client can't resolve shows nothing: catch one that lost its separators.
-- A texture replaces an atlas or a portrait, and an atlas a texture.
function Region:SetTexture(texture)
    assert(type(texture) ~= "string" or texture:find("[\\/]"), "texture path without separators: " .. tostring(texture))
    self.texture = texture
    self.atlas = nil
    self.portraitDisplayID = nil
end

-- Edit boxes fire OnTextChanged (userInput false) when set from code.
function Region:SetText(text)
    self.text = text
    self.highlighted = nil
    if self.frameType == "EditBox" then
        self:RunScript("OnTextChanged", false)
    end
end

function Region:GetText()
    return self.text or ""
end

-- Edit boxes: HighlightText() selects the whole text (a part of it isn't
-- modelled), until the text is set or typed over: a character typed then
-- replaces it, Backspace deletes it all (EditBoxKey).
function Region:HighlightText(first, last)
    self.highlighted = (first or 0) == 0 and (last or -1) == -1 and self:GetText() ~= "" or nil
end

function Region:SetAlpha(alpha)
    self.alpha = alpha
end

function Region:GetAlpha()
    return self.alpha or 1
end

function Region:SetTextColor(r, g, b)
    self.textColor = { r = r, g = g, b = b }
end

-- The edit box with the keyboard focus: world.focus. It loses it to
-- ClearFocus, another edit box's SetFocus, or hiding (OnEditFocusLost).
local function LoseFocus()
    local focus = world.focus
    if focus then
        world.focus = nil
        focus:RunScript("OnEditFocusLost")
    end
end

function Region:SetFocus()
    if world.focus ~= self then
        LoseFocus()
        world.focus = self
    end
end

function Region:ClearFocus()
    if world.focus == self then
        LoseFocus()
    end
end

function Region:HasFocus()
    return world.focus == self
end

-- Typing stops at the limit (0: none).
function Region:SetMaxLetters(maxLetters)
    self.maxLetters = maxLetters
end

-- Check buttons.
function Region:SetChecked(checked)
    self.checked = checked and true or false
end

function Region:GetChecked()
    return self.checked == true
end

function Region:CreateFontString()
    local fontString = NewRegion({ owner = self, frameType = "FontString" })
    table.insert(world.fontStrings, fontString)
    return fontString
end

function Region:RegisterEvent(event)
    self.events[event] = true
end

function Region:UnregisterEvent(event)
    self.events[event] = nil
end

function Region:UnregisterAllEvents()
    self.events = {}
    self.allEvents = nil
end

function Region:RegisterAllEvents()
    self.allEvents = true
end

function Region:SetScript(name, func)
    self.scripts[name] = func
end

function Region:GetScript(name)
    return self.scripts[name]
end

function Region:Show()
    if not self.shown then
        self.shown = true
        self:RunScript("OnShow")
    end
end

function Region:Hide()
    if self.shown then
        self.shown = false
        self:RunScript("OnHide")
        if world.focus and not world.focus:IsVisible() then
            LoseFocus()
        end
    end
end

function Region:SetShown(shown)
    if shown then
        self:Show()
    else
        self:Hide()
    end
end

-- Buttons start enabled. While disabled, the client runs OnEnter and OnLeave
-- only after SetMotionScriptsWhileDisabled(true).
function Region:SetEnabled(enabled)
    self.enabled = enabled and true or false
end

function Region:IsEnabled()
    return self.enabled ~= false
end

function Region:Enable()
    self:SetEnabled(true)
end

function Region:Disable()
    self:SetEnabled(false)
end

function Region:SetMotionScriptsWhileDisabled(motionScripts)
    self.motionScriptsWhileDisabled = motionScripts
end

-- Shown along with all its parents.
-- Like the client's, a texture is visible only while its frame is.
function Region:IsVisible()
    local parent = self.parent or self.owner
    return self.shown and (parent == nil or parent:IsVisible())
end

function Region:SetScale(scale)
    self.scale = scale
end

function Region:GetEffectiveScale()
    local scale = self.scale or 1
    return self.parent and scale * self.parent:GetEffectiveScale() or scale
end

function Region:IsShown()
    return self.shown
end

-- Forbidden frames (the store, secure dialogs) aren't modelled.
function Region:IsForbidden()
    return false
end

-- world.mouseOver: the frame under the mouse (only pins are modelled).
function Region:IsMouseOver()
    return world.mouseOver == self
end

-- Mouse input, as set: whether the frame takes clicks (EnableMouse) and the wheel
-- (EnableMouseWheel), and whether it clips its children. Frames start with neither.
function Region:EnableMouse(enabled)
    self.mouseEnabled = enabled and true or false
end

function Region:IsMouseEnabled()
    return self.mouseEnabled == true
end

function Region:EnableMouseWheel(enabled)
    self.mouseWheelEnabled = enabled and true or false
end

function Region:IsMouseWheelEnabled()
    return self.mouseWheelEnabled == true
end

-- Clicks off: the frame still gets the mouse's motion (OnEnter, OnLeave), clicks go on below.
function Region:SetMouseClickEnabled(enabled)
    self.mouseClickDisabled = not enabled
end

function Region:IsMouseClickEnabled()
    return self.mouseEnabled == true and not self.mouseClickDisabled
end

-- Whether the mouse is over this frame and no frame above it takes the mouse's motion (the
-- map's frames: see world:MapFrameUnderMouse).
function Region:IsMouseMotionFocus()
    return world:MapFrameUnderMouse("LeftButton", true) == self
end

function Region:SetClipsChildren(clips)
    self.clipsChildren = clips and true or false
end

function Region:DoesClipChildren()
    return self.clipsChildren == true
end

-- The buttons whose clicks go on to the frame below: each call replaces the set.
function Region:SetPassThroughButtons(...)
    self.passThroughButtons = {}
    for _, button in ipairs({ ... }) do
        self.passThroughButtons[button] = true
    end
end

-- Every frame starts at level 1 (tests only compare levels).
function Region:GetFrameLevel()
    return self.frameLevel or 1
end

function Region:SetFrameLevel(level)
    self.frameLevel = level
end

function Region:SetID(id)
    self.id = id
end

function Region:GetID()
    return self.id
end

-- self.point: the first anchor's point; self.anchors: every anchor, like GetPoint.
function Region:ClearAllPoints()
    self.point = nil
    self.anchors = {}
    self.allPointsOnParent = nil
end

-- The client keeps anchor offsets as 32-bit floats: GetPoint doesn't always
-- return the number given to SetPoint (e.g. one read back from saved variables).
local function ToFloat32(value)
    if not string.pack then
        return value
    end
    local stored = string.unpack("f", string.pack("f", value))
    return math.tointeger(stored) or stored
end

-- SetPoint(point [, relativeTo [, relativePoint]] [, x, y]), one anchor per point.
function Region:SetPoint(point, relativeTo, relativePoint, x, y)
    if type(relativeTo) == "number" then
        relativeTo, relativePoint, x, y = nil, nil, relativeTo, relativePoint
    end
    self.point = self.point or point
    self.anchors = self.anchors or {}
    local anchor = { point, relativeTo or self.parent, relativePoint or point, ToFloat32(x or 0), ToFloat32(y or 0) }
    for index, existing in ipairs(self.anchors) do
        if existing[1] == point then
            self.anchors[index] = anchor
            return
        end
    end
    table.insert(self.anchors, anchor)
end

function Region:GetNumPoints()
    return #(self.anchors or {})
end

function Region:GetPoint(index)
    local anchor = (self.anchors or {})[index or 1]
    if anchor then
        return unpack(anchor, 1, 5)
    end
end

-- Nameplate regions can't be measured in combat (the client errors), nor
-- anything inside them.
local function CheckMeasurable(region)
    local ancestor = region
    while ancestor do
        assert(
            not (world.inCombat and ancestor.restrictedInCombat),
            "Action[FrameMeasurement] failed because[Can't measure restricted regions]"
        )
        ancestor = ancestor.parent or ancestor.owner
    end
end

-- A point's offset from the bottom left corner of a width x height rect.
local function PointOffset(point, width, height)
    local x = point:find("LEFT") and 0 or point:find("RIGHT") and width or width / 2
    local y = point:find("BOTTOM") and 0 or point:find("TOP") and height or height / 2
    return x, y
end

-- What a point fixes on each axis: "min", "max" or "center".
local function PointParts(point)
    local x = point:find("LEFT") and "min" or point:find("RIGHT") and "max" or "center"
    local y = point:find("BOTTOM") and "min" or point:find("TOP") and "max" or "center"
    return x, y
end

-- Start and size on one axis: two fixed parts give both, one takes the
-- region's own size.
local function SolveAxis(fixed, size)
    local min, max, center = fixed.min, fixed.max, fixed.center
    if min and max then
        return min, max - min
    elseif min and center then
        return min, 2 * (center - min)
    elseif max and center then
        return 2 * center - max, 2 * (max - center)
    elseif min then
        return min, size
    elseif max then
        return max - size, size
    end
    return center - size / 2, size
end

-- The region's rect on screen (left, bottom, width, height) from all its
-- anchors, like the client's layout (UIParent is the screen; scales aren't
-- applied). Fake only, and never restricted: for tests to look at.
function Region:GetScreenRect()
    if self == UIParent then
        return 0, 0, self.width, self.height
    end
    if self:GetNumPoints() == 0 then
        return nil
    end
    local xs, ys = {}, {}
    for _, anchor in ipairs(self.anchors) do
        local point, relativeTo, relativePoint, x, y = unpack(anchor, 1, 5)
        local relativeLeft, relativeBottom, relativeWidth, relativeHeight
        if relativeTo then
            relativeLeft, relativeBottom, relativeWidth, relativeHeight = relativeTo:GetScreenRect()
        end
        if not relativeLeft then
            return nil
        end
        local relativeX, relativeY = PointOffset(relativePoint, relativeWidth, relativeHeight)
        local xPart, yPart = PointParts(point)
        xs[xPart] = relativeLeft + relativeX + x
        ys[yPart] = relativeBottom + relativeY + y
    end
    local left, width = SolveAxis(xs, self.width or 0)
    local bottom, height = SolveAxis(ys, self.height or 0)
    return left, bottom, width, height
end

-- The size its anchors give it, or else the size it was given.
function Region:GetWidth()
    CheckMeasurable(self)
    return select(3, self:GetScreenRect()) or self.width or 0
end

function Region:GetHeight()
    CheckMeasurable(self)
    return select(4, self:GetScreenRect()) or self.height or 0
end

-- A texture of one color (the overlay's line).
function Region:SetColorTexture(r, g, b, a)
    self.color = { r, g, b, a }
end

-- The part of its file a texture shows.
function Region:SetTexCoord(...)
    self.texCoord = { ... }
end

-- Textures draw in a layer and sublevel ("ARTWORK", 0 unless set).
function Region:SetDrawLayer(layer, subLevel)
    assert(subLevel == nil or (subLevel >= -8 and subLevel <= 7), "draw sublevels range from -8 to 7")
    self.drawLayer, self.drawSubLevel = layer, subLevel or 0
end

function Region:GetDrawLayer()
    return self.drawLayer or "ARTWORK", self.drawSubLevel or 0
end

-- A frame on its parent's frame level instead of the one above.
function Region:SetUsingParentLevel(using)
    self.usingParentLevel = using
end

-- The region's bottom left corner on screen. Fake only, like GetScreenRect.
function Region:GetBottomLeftCorner()
    local left, bottom = self:GetScreenRect()
    return left, bottom
end

function Region:GetLeft()
    CheckMeasurable(self)
    return (self:GetScreenRect())
end

function Region:GetBottom()
    CheckMeasurable(self)
    return select(2, self:GetScreenRect())
end

function Region:GetRight()
    CheckMeasurable(self)
    local left, _, width = self:GetScreenRect()
    return left and left + width
end

function Region:GetTop()
    CheckMeasurable(self)
    local _, bottom, _, height = self:GetScreenRect()
    return bottom and bottom + height
end

function Region:GetName()
    return self.name
end

function Region:GetAttribute(name)
    return (self.attributes or {})[name]
end

-- Tests mark frames protected (protected children make a frame protected).
function Region:IsProtected()
    return self.protected == true
end

function Region:SetMovable(movable)
    self.movable = movable
end

function Region:IsMovable()
    return self.movable == true
end

function Region:SetUserPlaced(userPlaced)
    self.userPlaced = userPlaced
end

function Region:IsUserPlaced()
    return self.userPlaced == true
end

-- Like the client: only movable frames move, and they become user-placed.
function Region:StartMoving()
    assert(self.movable, "StartMoving on a frame that isn't movable")
    assert(not (world.inCombat and self.protected), "ADDON_ACTION_BLOCKED: StartMoving")
    self.moving = true
    self.userPlaced = true
end

-- Drops the frame at world.dropAt, re-anchored to UIParent like the client does.
function Region:StopMovingOrSizing()
    if self.moving then
        self.moving = false
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", world.dropAt.x, world.dropAt.y)
    end
end

function Region:SetSize(width, height)
    assert(not self.allPointsOnParent, SIZED_ON_PARENT)
    self.width, self.height = width, height
end

function Region:SetAtlas(atlas)
    self.atlas = atlas
    self.texture = nil
end

function Region:GetTexture()
    return self.texture
end

function Region:GetAtlas()
    return self.atlas
end

function Region:RemoveMaskTexture(mask)
    for index, applied in ipairs(self.masks or {}) do
        if applied == mask then
            table.remove(self.masks, index)
            return
        end
    end
end

-- Text measures as about 6 pixels a character.
function Region:GetStringWidth()
    return #(self.text or "") * 6
end

-- A text's horizontal alignment ("CENTER" when never set, as a font string's).
function Region:SetJustifyH(justify)
    self.justifyH = justify
end

function Region:GetJustifyH()
    return self.justifyH or "CENTER"
end

-- Model scenes (ModelScene): a camera, a light, and actors.
local Actor = {}
Actor.__index = Actor

function Region:CreateActor()
    return setmetatable({ scene = self, yaw = 0 }, Actor)
end

function Region:SetCameraPosition(x, y, z)
    self.cameraPosition = { x = x, y = y, z = z }
end

function Region:SetCameraOrientationByYawPitchRoll(yaw, pitch, roll)
    self.cameraOrientation = { yaw = yaw, pitch = pitch, roll = roll }
end

-- Radians, across the frame's diagonal.
function Region:GetCameraFieldOfView()
    return 0.9
end

function Region:SetCameraFarClip(distance)
    self.cameraFarClip = distance
end

function Region:SetLightVisible(visible)
    self.lightVisible = visible
end

function Region:SetLightType(lightType)
    self.lightType = lightType
end

function Region:SetLightDirection(x, y, z)
    self.lightDirection = { x = x, y = y, z = z }
end

function Region:SetLightAmbientColor(r, g, b)
    self.lightAmbient = { r = r, g = g, b = b }
end

function Region:SetLightDiffuseColor(r, g, b)
    self.lightDiffuse = { r = r, g = g, b = b }
end

-- Actors: the creature display shown, and where it faces. Not frames: a bare
-- actor (no template) takes no scripts, so OnModelLoaded can't be set (measured
-- in game). The model loads asynchronously, as the client's: tests call Load.
-- Its bounding box is world.modelBoxes[displayID] ({ width, depth, height }),
-- else a man's.
function Actor:SetModelByCreatureDisplayID(displayID)
    self.displayID = displayID
    self.loaded = false
    return true
end

function Actor:ClearModel()
    self.displayID = nil
    self.loaded = false
end

function Actor:Load()
    self.loaded = true
end

function Actor:IsLoaded()
    return self.loaded == true
end

function Actor:GetActiveBoundingBox()
    if not self.loaded then
        return nil
    end
    local box = world.modelBoxes[self.displayID] or { 1, 1, 2 }
    local width, depth, height = box[1], box[2], box[3]
    -- Six numbers, min then max, not the two vectors the API docs say (measured in game).
    return -depth / 2, -width / 2, 0, depth / 2, width / 2, height
end

function Actor:SetUseCenterForOrigin(x, y, z)
    self.centerForOrigin = { x = x, y = y, z = z }
end

function Actor:SetYaw(yaw)
    self.yaw = yaw
end

function Actor:GetYaw()
    return self.yaw
end

function Region:SetDesaturated(desaturated)
    self.desaturated = desaturated
end

function Region:CreateTexture()
    local texture = NewRegion({ owner = self })
    table.insert(world.textures, texture)
    return texture
end

-- Animation groups: only whether they play is observed (`playing`).
local AnimationGroup = {}
AnimationGroup.__index = AnimationGroup

local Animation = {}
Animation.__index = Animation
for _, name in ipairs({ "SetTarget", "SetFromAlpha", "SetToAlpha", "SetDuration", "SetOrder", "SetSmoothing" }) do
    Animation[name] = NoOp
end

function AnimationGroup:CreateAnimation()
    return setmetatable({}, Animation)
end

function AnimationGroup:SetLooping(looping)
    self.looping = looping
end

function AnimationGroup:Play()
    self.playing = true
end

function AnimationGroup:Stop()
    self.playing = false
end

function AnimationGroup:IsPlaying()
    return self.playing
end

function Region:CreateAnimationGroup()
    self.animationGroups = self.animationGroups or {}
    local group = setmetatable({ playing = false }, AnimationGroup)
    table.insert(self.animationGroups, group)
    return group
end

-- Item buttons.
function Region:GetNormalTexture()
    self.normalTexture = self.normalTexture or self:CreateTexture()
    return self.normalTexture
end

function Region:SetMatchesSearch(matches)
    self.matchesSearch = matches
end

-- A creature's portrait on a texture: texture.portraitDisplayID.
function SetPortraitTextureFromCreatureDisplayID(texture, displayID)
    assert(type(displayID) == "number", "a display ID")
    texture.texture = nil
    texture.portraitDisplayID = displayID
end

-- The frame's anchors: "TOPLEFT UIParent BOTTOMLEFT 300 400", joined with "; ".
function world:Anchor(frame)
    local parts = {}
    for index = 1, frame:GetNumPoints() do
        local point, relativeTo, relativePoint, x, y = frame:GetPoint(index)
        local relativeName = relativeTo == UIParent and "UIParent" or tostring(relativeTo and relativeTo.name)
        table.insert(parts, ("%s %s %s %s %s"):format(point, relativeName, relativePoint, x, y))
    end
    return table.concat(parts, "; ")
end

function Region:IsEventRegistered(event)
    return self.events[event] == true
end

function Region:GetSize()
    return self:GetWidth(), self:GetHeight()
end

function Region:GetButtonState()
    return self.buttonState or "NORMAL"
end

-- Not protected: addons may set it in combat.
function Region:SetButtonState(state)
    self.buttonState = state
end

-- self.tint: "white" or "blue" for Blizzard's usable and short of power icon
-- colors, else { r, g, b }. self.tintAlpha: the color's alpha, when given.
function Region:SetVertexColor(r, g, b, a)
    self.tintAlpha = a
    if r == 1 and g == 1 and b == 1 then
        self.tint = "white"
    elseif r == 0.5 and g == 0.5 and b == 1 then
        self.tint = "blue"
    else
        self.tint = { r, g, b }
    end
end

-- White until tinted, like the client's.
function Region:GetVertexColor()
    if self.tint == nil or self.tint == "white" then
        return 1, 1, 1, self.tintAlpha or 1
    elseif self.tint == "blue" then
        return 0.5, 0.5, 1, self.tintAlpha or 1
    end
    return self.tint[1], self.tint[2], self.tint[3], self.tintAlpha or 1
end

Region.SetMouseMotionEnabled = NoOp

-- The clicks a frame takes ("AnyUp", "LeftButtonDown"...) from keys: without
-- any registered, every click (the cosmetic default).
function Region:RegisterForClicks(...)
    self.registeredClicks = { ... }
end
function Region:CreateMaskTexture()
    return NewRegion({ owner = self })
end

function Region:AddMaskTexture(mask)
    self.masks = self.masks or {}
    table.insert(self.masks, mask)
end

-- Wraps nothing: one line.
function Region:GetStringHeight()
    return 12
end
function Region:SetFrameStrata(strata)
    self.strata = strata
end
function Region:GetFrameStrata()
    return self.strata or "MEDIUM"
end
-- Brought above the frames of its strata: self.raised counts how often.
function Region:Raise()
    self.raised = (self.raised or 0) + 1
end

client.Region = Region
client.NoOp = NoOp
client.NewRegion = NewRegion
