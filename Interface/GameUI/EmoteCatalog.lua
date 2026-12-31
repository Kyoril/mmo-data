-- Copyright (C) 2019 - 2025, Kyoril. All rights reserved.
--
-- Which rows the emote window lists: categories, folding, search and scrolling. No frame access, so that
-- the unit tests (client_ui_tests) can run this file without a UI.
--
-- A row is either the header of a category ({ category, count, collapsed }) or a line of emotes
-- ({ emotes }). Emotes are the tables of GetEmoteInfo.

EmoteCatalog = {
    EMOTES_PER_ROW = 2,
    HEADER_HEIGHT = 64,
    EMOTE_HEIGHT = 120,
};

-- In the order they are listed.
EmoteCatalog.CATEGORIES = {
    { id = "GESTURES", label = "EMOTELIST_CATEGORY_GESTURES" },
    { id = "POSES", label = "EMOTELIST_CATEGORY_POSES" },
    { id = "MOODS", label = "EMOTELIST_CATEGORY_MOODS" },
};

-- By emote_type (src/shared/game/emote_defs.h): one shot, pose, mood, pose variant, cycle pose.
local CATEGORY_BY_TYPE = { [0] = 1, [1] = 2, [2] = 3, [3] = 2, [4] = 2 };

-- Lower case, also for letters outside of ASCII where the theme brings its search along.
local function Fold(text)
    return (Wayfinder_SearchText or string.lower)(text or "");
end

function EmoteCatalog.GetCategory(emote)
    return EmoteCatalog.CATEGORIES[CATEGORY_BY_TYPE[emote.type] or 1];
end

-- The words of a search, all of which have to match. Commands may be written with their slash.
local function GetTerms(query)
    local terms = {};
    for term in Fold(query):gmatch("%S+") do
        term = term:gsub("^/", "");
        if term ~= "" then
            table.insert(terms, term);
        end
    end
    return terms;
end

local function Matches(emote, terms)
    if #terms == 0 then
        return true;
    end

    local name = Fold(emote.name);
    local category = Localize(EmoteCatalog.GetCategory(emote).label);
    local words = " " .. Fold(table.concat({ emote.commands or "", emote.keywords or "", category }, " "));
    for _, term in ipairs(terms) do
        if not name:find(term, 1, true) and not words:find(" " .. term, 1, true) then
            return false;
        end
    end
    return true;
end

-- collapsed maps category ids to true. A search shows its hits in folded categories, too.
function EmoteCatalog.BuildRows(emotes, query, collapsed)
    local terms = GetTerms(query);
    local groups = {};
    for _, emote in ipairs(emotes) do
        if Matches(emote, terms) then
            local id = EmoteCatalog.GetCategory(emote).id;
            groups[id] = groups[id] or {};
            table.insert(groups[id], emote);
        end
    end

    local rows = {};
    for _, category in ipairs(EmoteCatalog.CATEGORIES) do
        local group = groups[category.id];
        if group then
            local isCollapsed = #terms == 0 and collapsed[category.id] == true;
            table.insert(rows, { category = category, count = #group, collapsed = isCollapsed });
            if not isCollapsed then
                for first = 1, #group, EmoteCatalog.EMOTES_PER_ROW do
                    table.insert(rows, { emotes = { table.unpack(group, first, math.min(first + EmoteCatalog.EMOTES_PER_ROW - 1, #group)) } });
                end
            end
        end
    end
    return rows;
end

function EmoteCatalog.GetRowHeight(row)
    return row.category and EmoteCatalog.HEADER_HEIGHT or EmoteCatalog.EMOTE_HEIGHT;
end

-- How many rows behind the first `offset` ones fit completely into the height.
function EmoteCatalog.CountVisible(rows, offset, height)
    local count = 0;
    for index = offset + 1, #rows do
        height = height - EmoteCatalog.GetRowHeight(rows[index]);
        if height < 0 then
            break;
        end
        count = count + 1;
    end
    return count;
end

-- The smallest offset at which the last row is visible.
function EmoteCatalog.GetMaxOffset(rows, height)
    local offset = #rows;
    while offset > 0 do
        height = height - EmoteCatalog.GetRowHeight(rows[offset]);
        if height < 0 then
            break;
        end
        offset = offset - 1;
    end
    return offset;
end

-- Index of the row with the emote, or nil.
function EmoteCatalog.FindRow(rows, emoteId)
    for index, row in ipairs(rows) do
        for _, emote in ipairs(row.emotes or {}) do
            if emote.id == emoteId then
                return index;
            end
        end
    end
    return nil;
end
