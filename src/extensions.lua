-- ============================================================
-- Implementace 3: Lua (pbx_lua)
-- extensions.conf obsahuje [time-routing-lua] se "switch => Lua";
-- název kontextu níže musí přesně odpovídat.
-- Volá se z extensions.conf přes: 220 -> Goto(time-routing-lua,200,1)
-- Po úpravě: module reload pbx_lua.so   (a dialplan reload)
-- ============================================================

-- Pracovní doba Po-Pá 08:00-16:00 (systémový čas, stejně jako GotoIfTime).
-- Hranice 16:00 se může od GotoIfTime lišit o jednu minutu.
local function is_open()
    local t = os.date("*t")                 -- t.wday: 1 = neděle ... 7 = sobota
    local minutes = t.hour * 60 + t.min
    local workday = (t.wday >= 2 and t.wday <= 6)
    return workday and minutes >= 8 * 60 and minutes < 16 * 60
end

extensions = {
    ["time-routing-lua"] = {
        ["200"] = function(context, extension)
            app.noop("--- LUA: Kontrola casu - fronta - schranka ---")

            -- Testovací přepínač: dialplan set global FORCE_CLOSED 1
            local forced = channel.FORCE_CLOSED:get()

            if forced ~= "1" and is_open() then
                app.noop("--- LUA: OTEVRENO - vstup do fronty ---")
                app.queue("recepce_fronta", "t", "", "", "30")

                -- Po vyřízeném hovoru je QUEUESTATUS prázdný -> pouze zavěsit
                local qs = channel.QUEUESTATUS:get()
                if qs == nil or qs == "" then
                    app.hangup()
                    return
                end
            end

            -- ZAVŘENO nebo nikdo nezvedl: hláška + hlasová schránka
            app.noop("--- LUA: ZAVRENO nebo nikdo nezvedl - Voicemail ---")
            app.playback("tt-monkeys")
            app.voicemail("101@default", "s")
            app.hangup()
        end;
    };
}
