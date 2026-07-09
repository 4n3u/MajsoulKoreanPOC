MjsLua.log("[korean_poc] loaded")

local unpack_args = table.unpack or unpack

local function pack_args(...)
    return { n = select("#", ...), ... }
end

local kr = (ELangStr and ELangStr.Kr) or "kr"
local jp = (ELangStr and ELangStr.Jp) or "jp"

local kr_font_ready = false
local init_loading = false
local init_completed = false

local function apply_japanese_display_language()
    if GameMgr and GameMgr.Inst then
        GameMgr.Inst.prefer_language = jp
    end

    if LangMgr then
        LangMgr.prefer_language = jp
        LangMgr.is_cn_lang = false
        LangMgr.is_alphabet_lang = false
    end
end

local function apply_korean_display_language()
    if not (GameMgr and GameMgr.Inst and LangMgr) then
        return false, "language globals unavailable"
    end

    -- client_language controls the client region/channel. Keep it Japanese.
    if GameMgr.Inst.client_language ~= jp then
        return false,
            "expected JP client, got " .. tostring(GameMgr.Inst.client_language)
    end

    -- Change only the displayed language and its derived layout flags.
    GameMgr.Inst.prefer_language = kr
    LangMgr.prefer_language = kr
    LangMgr.is_cn_lang = false
    LangMgr.is_alphabet_lang = true

    return true
end

-- Load the Korean fonts before any part of GameMgr initialization runs.
local game_init_hook = MjsLua.hook("GameMgr.Init", function(orig, self, ...)
    if init_loading then
        MjsLua.warn(
            "[korean_poc] duplicate GameMgr.Init ignored while initialization is active"
        )
        return
    end

    if init_completed then
        local results = pack_args(pcall(orig, self, ...))
        if not results[1] then
            MjsLua.error(
                "[korean_poc] GameMgr.Init failed: " .. tostring(results[2])
            )
            return
        end
        return unpack_args(results, 2, results.n)
    end

    init_loading = true

    local args = pack_args(...)
    local callback_handled = false
    local original_started = false

    local function start_original_once()
        if original_started then
            return
        end

        original_started = true

        -- This runs after the mjslib trampoline has returned, so protect it.
        local results = pack_args(pcall(
            orig,
            self,
            unpack_args(args, 1, args.n)
        ))

        init_loading = false

        if not results[1] then
            init_completed = false
            MjsLua.error(
                "[korean_poc] deferred GameMgr.Init failed: "
                    .. tostring(results[2])
            )
            return
        end

        init_completed = true
    end

    local function resume_game()
        if callback_handled then
            return
        end

        callback_handled = true

        local validation = pack_args(pcall(function()
            return LuaTools.LoadFont("kr/kr.ttf")
        end))

        kr_font_ready = validation[1] and validation[2] ~= nil

        if kr_font_ready then
            MjsLua.log("[korean_poc] fonts/kr loaded")
        else
            pcall(apply_japanese_display_language)
            MjsLua.error(
                "[korean_poc] fonts/kr unavailable; continuing in Japanese: "
                    .. tostring(validation[2])
            )
        end

        start_original_once()
    end

    MjsLua.log("[korean_poc] loading fonts/kr before GameMgr.Init")

    local load_started = pack_args(pcall(function()
        return LuaTools.LoadGroup("fonts/kr", resume_game, nil)
    end))

    if not load_started[1] then
        MjsLua.error(
            "[korean_poc] could not start fonts/kr load: "
                .. tostring(load_started[2])
        )
        resume_game()
    end

    -- resume_game() invokes the original after the group has loaded.
end)

local lang_hook = MjsLua.hook("LangMgr.Init", function(orig, ...)
    local results = pack_args(pcall(orig, ...))

    if not results[1] then
        MjsLua.error(
            "[korean_poc] LangMgr.Init failed: " .. tostring(results[2])
        )
        return
    end

    local ok, err = pcall(function()
        if not kr_font_ready then
            apply_japanese_display_language()
            MjsLua.warn(
                "[korean_poc] Korean display disabled because fonts/kr is unavailable"
            )
            return
        end

        local applied, reason = apply_korean_display_language()
        if not applied then
            apply_japanese_display_language()
            MjsLua.error("[korean_poc] " .. tostring(reason))
            return
        end

        MjsLua.log(
            "[korean_poc] language ready: client="
                .. tostring(GameMgr.Inst.client_language)
                .. " prefer="
                .. tostring(GameMgr.Inst.prefer_language)
        )
    end)

    if not ok then
        pcall(apply_japanese_display_language)
        MjsLua.error(
            "[korean_poc] Korean language setup failed: " .. tostring(err)
        )
    end

    return unpack_args(results, 2, results.n)
end)

-- GameMgr.OnInit later copies GamePlatformInfo.prefer_language back to the
-- instance. Reapply only the display preference immediately before UI setup.
local ui_init_hook = MjsLua.hook("UIMgr.Init", function(orig, self, ...)
    local setup_ok, setup_err = pcall(function()
        if kr_font_ready then
            local applied, reason = apply_korean_display_language()
            if not applied then
                apply_japanese_display_language()
                error(reason)
            end
        else
            apply_japanese_display_language()
        end
    end)

    if not setup_ok then
        pcall(apply_japanese_display_language)
        MjsLua.error(
            "[korean_poc] failed to prepare UI language: "
                .. tostring(setup_err)
        )
    end

    local results = pack_args(pcall(orig, self, ...))
    if not results[1] then
        MjsLua.error(
            "[korean_poc] UIMgr.Init failed: " .. tostring(results[2])
        )
        return
    end

    return unpack_args(results, 2, results.n)
end)

MjsLua.log(
    "[korean_poc] hooks: GameMgr.Init="
        .. tostring(game_init_hook ~= nil)
        .. " LangMgr.Init="
        .. tostring(lang_hook ~= nil)
        .. " UIMgr.Init="
        .. tostring(ui_init_hook ~= nil)
)
