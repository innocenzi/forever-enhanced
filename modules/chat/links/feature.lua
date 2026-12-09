-- Link to chat: an entry putting a link in chat (ns:LinkInChat, core/chatlinks.lua)
-- in the menus of items (Alt Right Click on a bag or bank item, under Open in
-- encyclopedia), quests (in the quest log, the objective tracker and the quest
-- details window, under Open in encyclopedia: core/questmenus.lua) and recipes
-- (Right Click in the profession window's list, first).
--
-- Files of this slice:
--   feature.lua  registration and lifecycle (this file)
--   locales.lua  strings
--   menus.lua    the menu entries

local _, ns = ...

local Links = ns:RegisterFeature("chat", "links", {
    page = "social",
    order = 5,
})

-- The click shield takes Alt clicks only while some feature adds item menu entries.
function Links:OnEnable()
    ns:RefreshItemButtons()
end

function Links:OnDisable()
    ns:RefreshItemButtons()
end
