--!nocheck
-- ForzaVICE v2.0 Wave 4 offline integration tests (run via vise-mod-test.exe).

local T = require("vise_test")

T.test("main loads cleanly and logs startup banner", function()
    T.wait(50)
    T.logged("ForzaVICE")
    T.logged("O toggle")
end)

T.test("O toggles ForzaVICE OFF and back ON", function()
    T.press("O")
    T.wait(100)
    T.logged("toggled OFF")

    T.press("O")
    T.wait(100)
    T.logged("toggled ON")
end)

T.test("Gamepad chord RB+DPAD_DOWN toggles ON and OFF", function()
    T.pad_hold("RB")
    T.pad_press("DPAD_DOWN")
    T.pad_release("RB")
    T.wait(80)
    T.logged("toggled OFF")

    T.pad_hold("RB")
    T.pad_press("DPAD_DOWN")
    T.pad_release("RB")
    T.wait(80)
    T.logged("toggled ON")
end)

T.test("Hud extended Unicode routing and 10-language rendering", function()
    local Hud = require("forzavice/hud")
    local Engine = require("forzavice/scoring")
    Engine.init()

    T.equal(Hud.has_extended_unicode("Dérapage"), false)
    T.equal(Hud.has_extended_unicode("Ultimate Drift"), false)
    T.equal(Hud.has_extended_unicode("Poślizg"), true)   -- Polish ś
    T.equal(Hud.has_extended_unicode("Sürüş"), true)     -- Turkish ş
    T.equal(Hud.has_extended_unicode("Дрифт"), true)     -- Russian Cyrillic

    T.equal(Hud.utf8_upper("dérapage", "fr"), "DÉRAPAGE")
    T.equal(Hud.utf8_upper("poślizg", "pl"), "POŚLIZG")
    T.equal(Hud.utf8_upper("drift", "tr"), "DRİFT")
    T.equal(Hud.utf8_upper("дрифт", "ru"), "ДРИФТ")

    for _, code in { "fr", "en", "es", "de", "it", "pt", "nl", "pl", "tr", "ru" } do
        Engine.set_lang(code)
        Engine.debug_inject_event("set_in_vehicle", { in_vehicle = true })
        Engine.debug_inject_event("drift", { angle = 40, live = 900, points = 900, tier = 3 })
        Hud.reset_queue()
        Hud.step_queue(0.016, Engine.snapshot)
        Hud.draw(Engine.snapshot)
    end
    Engine.set_lang("fr")
end)

T.test("Juice defaults to 16% SFX volume and gates subtle UI cues", function()
    local Juice = require("forzavice/juice")
    Juice.init()
    T.near(Juice.default_volume(), 0.16, 1e-4)
    T.equal(Juice.is_subtle_cue("ui_focus"), true)
    T.equal(Juice.is_subtle_cue("ui_step"), true)
    T.equal(Juice.is_subtle_cue("ui_tab"), true)
    T.equal(Juice.is_subtle_cue("ui_toggle_on"), true)
    T.equal(Juice.is_subtle_cue("ui_toggle_off"), true)
    T.equal(Juice.is_subtle_cue("ui_back"), true)
    T.equal(Juice.is_subtle_cue("drift_tick"), true)
    T.equal(Juice.is_subtle_cue("bank"), false)

    T.equal(Juice.play_ui("ui_step", { sfx_vol = 0.16, subtle_sfx = false }), false)
    local off_ok = pcall(Juice.play_ui, "ui_toggle_off", { sfx_vol = 0.16, subtle_sfx = false })
    T.equal(off_ok, true)
    Juice.stop_all()
end)

T.test("phone_clone_pool allocates FIFO, keeps Settings last resort, and releases cleanly", function()
    local ClonePool = require("forzavice/phone_clone_pool")
    ClonePool.reset()

    local c1, e1 = ClonePool.request({ key = "mod_a", name = "mod_a", label = "Mod A" })
    T.truthy(c1 ~= nil, e1)
    T.truthy(c1.stock_id ~= 2768156407, "Settings (0xA4FEB6F7) must not be picked first")

    -- Claim 8 more non-Settings slots
    for i = 2, 9 do
        local ci = ClonePool.request({ key = "mod_" .. i, name = "mod_" .. i, label = "Mod " .. i })
        T.truthy(ci ~= nil)
        T.truthy(ci.stock_id ~= 2768156407, "Settings must stay last resort until slot 10")
    end

    -- 10th claim must fall back to Settings (2768156407 / 0xA4FEB6F7)
    local last = ClonePool.request({ key = "mod_10", name = "mod_10", label = "Mod 10" })
    T.truthy(last ~= nil)
    T.equal(last.stock_id, 2768156407)
    T.equal(last.label_hash, 1598778991)

    -- 11th fails cleanly
    local none, err = ClonePool.request({ key = "mod_11", name = "mod_11", label = "Mod 11" })
    T.equal(none, nil)
    T.equal(err, "no_free_stock_slot")

    -- Release frees slot for reuse
    T.equal(ClonePool.release("mod_a"), true)
    local reused = ClonePool.request({ key = "mod_11", name = "mod_11", label = "Mod 11" })
    T.truthy(reused ~= nil)
    T.equal(reused.stock_id, c1.stock_id)
    ClonePool.reset()
end)

T.test("AppPhone 3D handset RT stays strictly <= 320 sprites across all 4 tabs and fr/en/pl/ru", function()
    local AppPhone = require("forzavice/app_phone")
    local Engine = require("forzavice/scoring")
    local Words = require("forzavice/words")
    Engine.init()
    AppPhone.init()

    T.near(Engine.snapshot.sfx_vol, 0.16, 1e-3)
    T.equal(Engine.snapshot.subtle_sfx, true)

    -- Cannot open when phone closed
    AppPhone.set_visible(true, false, { ped_phone_active = false })
    T.equal(AppPhone.visible, false)

    -- Opens cleanly when cockpit ped_phone_active is true
    AppPhone.set_visible(true, false, { ped_phone_active = true })
    T.equal(AppPhone.visible, true)
    AppPhone.set_visible(false)

    -- Verify back_home single "< " prefix
    T.truthy(string.find(Words.get("fr", "back_home"), "< ", 1, true) == 1)
    T.truthy(string.find(Words.get("en", "back_home"), "< ", 1, true) == 1)
    T.truthy(string.find(Words.get("fr", "back_home"), "< <", 1, true) == nil)

    -- Verify single ui_sfx cue per Engine action
    Engine.drain_ui_sfx()
    Engine.cycle_toggle_key(1)
    T.equal(#Engine.drain_ui_sfx(), 1)
    Engine.set_toggle_key("O")
    Engine.drain_ui_sfx()

    -- Verify sprite budget <= 320 across ALL 4 tabs and 4 diverse scripts (fr, en, pl, ru)
    AppPhone.set_visible(true, true)
    Engine.set_chapter(4)
    for _, lang in { "fr", "en", "pl", "ru" } do
        Engine.set_lang(lang)
        for _, tab in { "overview", "perks", "board", "records" } do
            AppPhone.set_tab(tab)
            AppPhone.step(0.016, Engine.snapshot, Engine)
            local sc = AppPhone.last_sprite_count()
            T.truthy(sc > 0 and sc <= 320, string.format("sprite budget exceeded on %s/%s: %d", lang, tab, sc))
        end
    end
    Engine.set_lang("fr")

    -- Verify Tab 1 row_song_action casing
    AppPhone.set_tab("overview")
    AppPhone.step(0.016, Engine.snapshot, Engine)
    local r1 = AppPhone.get_rows_for_test()
    T.truthy(r1[#r1].label ~= string.upper(r1[#r1].label))

    -- Verify Tab 2 dual AND perk requirements
    AppPhone.set_tab("perks")
    AppPhone.step(0.016, Engine.snapshot, Engine)
    local r2 = AppPhone.get_rows_for_test()
    T.equal(#r2, 6)
    T.truthy(string.find(tostring(r2[1].detail or ""), "150k", 1, true) ~= nil)
    T.truthy(string.find(tostring(r2[1].detail or ""), "25k", 1, true) ~= nil)

    -- Verify Tab 3 chapter-gated names + VIPs
    Engine.set_chapter(1)
    AppPhone.set_tab("board")
    AppPhone.step(0.016, Engine.snapshot, Engine)
    local ch1_count = #AppPhone.get_rows_for_test()
    local saw_vip = false
    local saw_pink_rabbit = false
    local saw_amnesia = false
    local rows_ch1 = AppPhone.get_rows_for_test()
    for _, row in rows_ch1 do
        if string.find(row.label, "Vakco", 1, true) or string.find(row.label, "t12lve", 1, true) then
            saw_vip = true
        end
        if string.find(row.label, "Pink Rabbit", 1, true) then
            saw_pink_rabbit = true
        end
        if string.find(row.label, "Amnesia", 1, true) then
            saw_amnesia = true
        end
    end
    T.equal(saw_vip, true)
    T.equal(saw_pink_rabbit, true)
    T.equal(saw_amnesia, true)
    -- Row 1 is the 2-subtab selector (Total Score / Best Chain)
    T.equal(rows_ch1[1].kind, "choice")
    T.equal(rows_ch1[1].step_count, 2)
    T.truthy(string.find(rows_ch1[#rows_ch1].label, "Kushamne", 1, true) ~= nil)
    T.equal(rows_ch1[#rows_ch1].detail, "12")
    Engine.set_chapter(4)
    AppPhone.step(0.016, Engine.snapshot, Engine)
    T.truthy(#AppPhone.get_rows_for_test() > ch1_count)

    -- Verify Tab 4 stepped menu cranté controls (8 keys, 10 langs, 7 sfx incl 16%)
    AppPhone.set_tab("records")
    AppPhone.set_selected_row(1)
    AppPhone.step(0.016, Engine.snapshot, Engine)
    local r4 = AppPhone.get_rows_for_test()
    T.equal(r4[1].step_count, 8)
    T.equal(r4[2].step_count, 10)
    T.equal(r4[3].step_count, 7)
    T.equal(r4[3].detail, "16%")

    -- Advance past open_guard_ticks (4 ticks) before testing input
    for _ = 1, 5 do
        AppPhone.step(0.016, Engine.snapshot, Engine)
    end

    -- Step Toggle Key O -> U via RIGHT
    T.hold("RIGHT")
    vise.wait(0)
    AppPhone.step(0.016, Engine.snapshot, Engine)
    T.release("RIGHT")
    vise.wait(0)
    T.equal(Engine.snapshot.toggle_key, "U")
    Engine.set_toggle_key("O")

    AppPhone.unload()
end)

T.test("AppPhone RT allocate/link/detach lifecycle restores prior entity RT", function()
    local AppPhone = require("forzavice/app_phone")
    local Engine = require("forzavice/scoring")
    Engine.init()
    AppPhone.init()

    T.reset()
    T.fake("PLAYER::PLAYER_PED_ID", "h", 1)
    T.fake("MOBILE::_GET_MOBILE_PHONE_MODEL_FOR_PED", "u64", 123456)
    T.fake("ENTITY::_GET_ENTITY_ATTACHED_TO_PED_RIGHT_HAND", "h", 99)
    T.fake("ENTITY::GET_ENTITY_MODEL", "u64", 123456)
    T.fake("GRAPHICS::_ALLOCATE_RENDER_TARGET", "i32", 77)
    T.fake("HUD::_GET_ENTITY_RENDER_TARGET_ID", "i32", 12)
    T.fake("MOBILE::_GET_MOBILE_PHONE_STATE_FOR_PED", "i32", 2)

    AppPhone.set_visible(true, false, { ped_phone_active = true })
    T.truthy(AppPhone.rt_state() ~= nil)
    T.equal(AppPhone.rt_state().id, 77)
    T.equal(AppPhone.rt_state().was, 12)

    -- Unload must restore prior RT (12) and deallocate (77)
    AppPhone.unload()
    T.equal(AppPhone.rt_state(), nil)
    T.truthy(T.call_count("GRAPHICS::_DEALLOCATE_RENDER_TARGET") >= 1)
    T.reset()
end)

T.test("Hud.draw_phone_prompts renders cleanly in fr/en/ru and mid_progress unlocks only perks 1-2", function()
    local Hud = require("forzavice/hud")
    local Engine = require("forzavice/scoring")
    Engine.init()

    Engine.debug_inject_event("mid_progress", {
        total_banked = 520000,
        best_chain = 54000,
        best_drift = 18400,
        best_jump_m = 42.6,
        max_kmh = 286.0,
    })
    local perks = Engine.snapshot.perks
    T.equal(#perks, 6)
    T.equal(perks[1].unlocked, true)
    T.equal(perks[2].unlocked, true)
    T.equal(perks[3].unlocked, false)
    T.equal(perks[4].unlocked, false)
    T.equal(perks[5].unlocked, false)
    T.equal(perks[6].unlocked, false)

    for _, lang in { "fr", "en", "ru" } do
        Engine.set_lang(lang)
        Hud.draw_phone_prompts(Engine.snapshot, { open = true, using_pad = true, has_adjust = true, has_select = true, home_active = true })
        Hud.draw_phone_prompts(Engine.snapshot, { open = true, using_pad = false, has_adjust = false, has_select = true, home_active = false })
    end
    Engine.set_lang("fr")
end)

T.test("Juice.preload() warms all 20 Lumina WAV cues once cleanly without crashing", function()
    local Juice = require("forzavice/juice")
    local Engine = require("forzavice/scoring")
    Engine.init()
    Juice.init()
    T.equal(#Juice.ALL_CUES, 20)
    -- In offline host without real XAudio2 device, preload must complete safely and run only once
    local n1 = Juice.preload(Engine.snapshot)
    local n2 = Juice.preload(Engine.snapshot)
    T.truthy(n1 >= 0)
    T.equal(n2, 0)
end)

T.test("Police pursuit mode switches HUD to red/blue strobe and applies x1.5 multiplier", function()
    local Hud = require("forzavice/hud")
    local RingCanvas = require("forzavice/ring_canvas")
    local Engine = require("forzavice/scoring")
    Engine.init()
    Engine.debug_inject_event("set_in_vehicle", { in_vehicle = true })
    Engine.debug_inject_event("chain_boost", { points = 2500 }) -- base mult x3.0
    T.near(Engine.snapshot.multiplier, 3.0, 1e-4)
    T.equal(Engine.snapshot.in_pursuit, false)

    -- Enter police chase: multiplier immediately becomes x4.5 (3.0 * 1.5)
    Engine.debug_inject_event("pursuit", { wanted = 3 })
    T.equal(Engine.snapshot.in_pursuit, true)
    T.equal(Engine.snapshot.wanted_level, 3)
    T.near(Engine.snapshot.multiplier, 4.5, 1e-4)
    T.near(Engine.snapshot.max_multiplier, 7.5, 1e-4)

    -- Verify red/blue strobe phases alternate cleanly and HUD/RingCanvas render with zero errors
    local r1, _ = RingCanvas.police_strobe(0.10)
    local r2, _ = RingCanvas.police_strobe(0.45)
    T.equal(r1, true)
    T.equal(r2, false)
    RingCanvas.step(0.06, Engine.snapshot)
    Hud.step_queue(0.016, Engine.snapshot)
    Hud.draw(Engine.snapshot)

    -- Exit chase: multiplier drops back to x3.0
    Engine.debug_inject_event("pursuit", { wanted = 0, clear = true })
    T.equal(Engine.snapshot.in_pursuit, false)
    T.near(Engine.snapshot.multiplier, 3.0, 1e-4)
end)
