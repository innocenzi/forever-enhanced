-- An NPC's own lines in the details pane: its model (turned by dragging,
-- zoomed by the wheel), then its facts (type, reaction, health, roles) in
-- the pane's grid.

local _, ns = ...

local L = ns.L
local Encyclopedia = ns:GetFeature("interface", "encyclopedia")
local Describe = Encyclopedia.Describe
local Details = Encyclopedia.Details

local NPCBlock = {}
Encyclopedia.NPCBlock = NPCBlock

local MODEL_HEIGHT = 200
-- How fast dragging turns the model: radians a pixel.
local MODEL_TURN_RATE = 0.02
-- The camera's distance from the model, as a scale of the distance that just
-- fits all of it: the whole creature by default, the wheel zooming in and out.
local MODEL_DISTANCE, MODEL_MIN_DISTANCE, MODEL_MAX_DISTANCE, MODEL_ZOOM_STEP = 1.1, 0.3, 3, 0.1
-- Creatures span a gnome to a dragon: the camera sees this far.
local MODEL_FAR_CLIP = 2000

-- Fits the camera to the model's bounding box once it's loaded (models load
-- asynchronously) and whenever the frame is resized. Creatures differ in size
-- by orders of magnitude, so a fixed distance can't frame them all. The camera
-- looks down -x at the actor's front, which turns about its center: the box's
-- footprint diagonal is the most it reaches sideways, however it's turned.
local function Frame(model)
    local actor = model.actor
    local width, height = model:GetSize()
    if not actor:IsLoaded() or width <= 0 or height <= 0 then
        return
    end
    -- Six numbers, not the two vectors the API docs say (measured in game).
    local minX, minY, minZ, maxX, maxY, maxZ = actor:GetActiveBoundingBox()
    if not maxZ then
        return
    end
    local halfDepth, halfWidth = (maxX - minX) / 2, (maxY - minY) / 2
    local halfHeight = (maxZ - minZ) / 2
    local reach = math.sqrt(halfDepth * halfDepth + halfWidth * halfWidth)
    -- The field of view is the frame's diagonal: the vertical one narrows as the
    -- frame widens (as Blizzard's ModelSceneMixin computes it).
    local aspect = width / height
    local tanVertical = math.tan(model:GetCameraFieldOfView() / 2 / math.sqrt(aspect * aspect + 1))
    local tanHorizontal = tanVertical * aspect
    -- The distance to the box's center that fits it whole, its near side included.
    local fit = reach + math.max(halfHeight / tanVertical, reach / tanHorizontal)
    model:SetCameraPosition(fit * model.distance, 0, (maxZ + minZ) / 2)
    model:SetCameraOrientationByYawPitchRoll(math.pi, 0, 0)
end

-- Runs only while there's work: a model loading (framed once it has, as a bare
-- actor takes no OnModelLoaded script) or a drag turning it with the cursor.
local function UpdateModel(model)
    if model.dragX then
        local x = GetCursorPosition()
        model.actor:SetYaw(model.actor:GetYaw() + (x - model.dragX) * MODEL_TURN_RATE)
        model.dragX = x
    end
    if model.loading and model.actor:IsLoaded() then
        model.loading = nil
        Frame(model)
    end
    if not model.dragX and not model.loading then
        model:SetScript("OnUpdate", nil)
    end
end

local function StopTurning(model)
    model.dragX = nil
end

local function CreateModel(parent)
    local model = CreateFrame("ModelScene", nil, parent)
    model:EnableMouse(true)
    model:EnableMouseWheel(true)
    model:SetCameraFarClip(MODEL_FAR_CLIP)
    -- Lit from over the camera's shoulder.
    model:SetLightVisible(true)
    model:SetLightType(Enum.ModelLightType.Directional)
    model:SetLightDirection(-0.7, 0.4, -0.6)
    model:SetLightAmbientColor(0.7, 0.7, 0.7)
    model:SetLightDiffuseColor(0.8, 0.8, 0.8)
    model.actor = model:CreateActor()
    -- Turns about its center, not its feet's origin.
    model.actor:SetUseCenterForOrigin(true, true, false)
    -- Dragging turns it, as Blizzard's model frames do.
    model:SetScript("OnMouseDown", function(self)
        self.dragX = GetCursorPosition()
        self:SetScript("OnUpdate", UpdateModel)
    end)
    model:SetScript("OnMouseUp", StopTurning)
    model:SetScript("OnHide", StopTurning)
    model:SetScript("OnSizeChanged", Frame)
    model:SetScript("OnMouseWheel", function(self, delta)
        self.distance =
            math.max(MODEL_MIN_DISTANCE, math.min(MODEL_MAX_DISTANCE, self.distance - delta * MODEL_ZOOM_STEP))
        Frame(self)
    end)
    local background = model:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0, 0, 0, 0.35)
    return model
end

function NPCBlock:Draw(layout, record)
    if record.displayID then
        local model = layout:Row("model", CreateModel, MODEL_HEIGHT)
        model.distance = MODEL_DISTANCE
        model.actor:SetYaw(0)
        -- Cleared first, so the last NPC's model doesn't pass for this one's loaded.
        model.actor:ClearModel()
        model.actor:SetModelByCreatureDisplayID(record.displayID)
        model.loading = true
        model:SetScript("OnUpdate", UpdateModel)
        Details.Model = model
    end
    local reaction, color = Describe:GetReaction(record)
    layout:Facts({
        { label = L["interface.encyclopedia.facts.type"], value = Describe:GetCreatureType(record) },
        { label = L["interface.encyclopedia.facts.diet"], value = Describe:GetDiet(record) },
        { label = L["interface.encyclopedia.facts.attackSpeed"], value = Describe:GetPetSpeed(record) },
        { label = L["interface.encyclopedia.facts.reaction"], value = reaction, color = color },
        { label = L["interface.encyclopedia.facts.health"], value = Describe:GetHealth(record) },
        { label = L["interface.encyclopedia.facts.roles"], value = Describe:GetRoles(record) },
    })
end
