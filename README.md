# Srovnání dialplanu `extensions.conf` / `.ael` / `.lua` — časové směrování, fronta a voicemail

*VoIP I, semestrální projekt, téma č. 10 — FEI VŠB-TU Ostrava*
*Autor: glu0025*

**Webová verze dokumentace:** https://hevik-jakub.github.io/voip-projekt/
**Repozitář:** https://github.com/Hevik-Jakub/voip-projekt

## Obsah

1. [Úvod](#1-úvod)
2. [Současný stav problematiky](#2-současný-stav-problematiky)
3. [Podrobný popis řešené varianty](#3-podrobný-popis-řešené-varianty)
4. [Srovnání jazyků](#4-srovnání-jazyků-podle-zkušeností-z-projektu)
5. [Důkazový balíček](#5-důkazový-balíček)
6. [Vlastní názor a přínos](#6-vlastní-názor-a-přínos)
7. [Závěr](#7-závěr)
8. [Reference](#8-reference)

## 1. Úvod

Projekt porovnává tři způsoby zápisu dialplanu v Asterisku: klasický `extensions.conf`, jazyk AEL (`extensions.ael`) a skriptování v Lua (`extensions.lua`, modul `pbx_lua`). Ve všech třech je implementována stejná funkce firemní ústředny:

1. **Časově podmíněné směrování**: pracovní doba Po–Pá 08:00–16:00.
2. **Logika fronty**: v pracovní době hovor vstoupí do fronty `recepce_fronta` (max. 30 s).
3. **Napojení na voicemail**: mimo pracovní dobu, nebo když nikdo frontu nezvedne, se přehraje hláška a hovor jde do hlasové schránky linky 101.

Díky shodné funkci jde jazyky porovnat na stejném chování.

## 2. Současný stav problematiky

Asterisk umožňuje zapsat dialplan více způsoby:

- **`extensions.conf`**: nejrozšířenější formát. Každý řádek je jedna *priorita*, větvení se dělá přes návěští a aplikace `Goto`, `GotoIf`, `GotoIfTime`.
- **`extensions.ael`**: strukturovaný jazyk s bloky `{ }`, podmínkami `if` / `ifTime` a vlastním kompilátorem (`pbx_ael`), který zápis převádí na priority.
- **`extensions.lua`**: dialplan jako skript. Modul `pbx_lua` se připojuje přes `switch => Lua` a každá extension je Lua funkce, ve které lze používat plnohodnotné programování (`os.date`, `if`, funkce).

Aktuální stav podpory jednotlivých jazyků ve zvolené verzi Asterisku je vždy dobré ověřit v dokumentaci (viz reference).

## 3. Podrobný popis řešené varianty

### 3.0 Přidělená varianta
Zadání tématu č. 10 jsem konzultoval s vyučujícím. Mám implementovat a porovnat
**všechny tři funkce dialplanu** ve všech třech jazycích (`extensions.conf`,
`extensions.ael`, `extensions.lua`):
1. časově podmíněné směrování,
2. logiku fronty,
3. napojení na voicemail.
Všechny tři funkce jsou součástí jednoho scénáře (kapitola 3.4), takže se dají porovnat
na stejném průchodu hovoru.

### 3.1 Prostředí

| | |
|---|---|
| Asterisk | 22.5.2 (balíček pro Ubuntu) |
| Systém | WSL2 (Ubuntu) na Windows |
| SIP | PJSIP, transport UDP 5060 |
| Klienti | Linphone, účty **101** (recepce) a **102** (volající) |
| Soubory | `src/` — `extensions.conf`, `extensions.ael`, `extensions.lua`, `pjsip.conf`, `queues.conf`, `voicemail.conf` |

Časová podmínka se vyhodnocuje podle **systémového času** počítače, na kterém Asterisk běží.

### 3.2 Čísla pro volání

Volá se z linky **102**. Linka 101 je člen fronty a zvedá hovory.

| Číslo | Co se spustí |
|---|---|
| **200** | implementace v `extensions.conf` (kontext `time-routing-conf`) |
| **210** | implementace v `extensions.ael` (kontext `time-routing-ael`) |
| **220** | implementace v `extensions.lua` (kontext `time-routing-lua`) |
| **201** | poslech hlasové schránky linky 101 |

Vstupní kontext `time-routing` (nastavený v `pjsip.conf`) hovor jen přesměruje na správný kontext podle čísla.

### 3.3 Proč mají implementace oddělené kontexty

V první verzi projektu měly všechny tři implementace stejný kontext `time-routing` a extension 200. Asterisk pak při načtení hlásil `Unable to register extension '200' ... already in use` a výpis dialplanu míchal řádky z různých souborů. Každá implementace proto dostala vlastní kontext a hovor se rozděluje podle čísla.

### 3.4 Logika (společná všem třem)

```
1. pokud FORCE_CLOSED = 1             -> ZAVŘENO
2. pokud je Po–Pá 08:00–16:00         -> Queue(recepce_fronta, max 30 s)
   - hovor vyřízen (QUEUESTATUS prázdný) -> zavěsit
   - nikdo nezvedl                       -> ZAVŘENO
3. ZAVŘENO: Playback(tt-monkeys) -> VoiceMail(101@default) -> Hangup
```

Proměnná `FORCE_CLOSED` je testovací přepínač pro všechny tři implementace. Vynutí stav ZAVŘENO bez úpravy souborů:

```
dialplan set global FORCE_CLOSED 1
dialplan set global FORCE_CLOSED 0
```

Hodnotu lze ověřit příkazem `dialplan show globals`. Příkaz `dialplan reload` vrací proměnnou na hodnotu z `[globals]` (0).

Fronta (`queues.conf`) používá strategii `ringall` a člena `PJSIP/101`. Z logu je vidět, že 30 s vzniká jako dva pokusy o vyzvánění (15 s a 10 s) s krátkou pauzou mezi nimi.

### 3.5 Jak je časová podmínka zapsána

| Jazyk | Zápis |
|---|---|
| conf | `GotoIfTime(08:00-16:00,mon-fri,*,*?open:closed)` |
| AEL | `ifTime (08:00-16:00\|mon-fri\|*\|*) { ... }` |
| Lua | vlastní funkce `is_open()` nad `os.date("*t")` (systémový čas, stejně jako `GotoIfTime`) |

Hranice 16:00 se v Lua může od `GotoIfTime` lišit o jednu minutu.

### 3.6 Ukázky kódu

**extensions.conf** (kontext `time-routing-conf`):

```
exten => 200,1,NoOp(--- CONF: Kontrola casu - fronta - schranka ---)
 same => n,GotoIf($["${FORCE_CLOSED}"="1"]?closed)
 same => n,GotoIfTime(08:00-16:00,mon-fri,*,*?open:closed)
 same => n(open),NoOp(--- CONF: OTEVRENO - vstup do fronty ---)
 same => n,Queue(recepce_fronta,t,,,30)
 same => n,GotoIf($["${QUEUESTATUS}"=""]?end)
 same => n(closed),NoOp(--- CONF: ZAVRENO nebo nikdo nezvedl - Voicemail ---)
 same => n,Playback(tt-monkeys)
 same => n,VoiceMail(101@default,s)
 same => n(end),Hangup()
```

**extensions.ael** (kontext `time-routing-ael`):

```
if ("${FORCE_CLOSED}" != "1") {
    ifTime (08:00-16:00|mon-fri|*|*) {
        Queue(recepce_fronta,t,,,30);
        if ("${QUEUESTATUS}" = "") {
            Hangup();
        }
    }
}
Playback(tt-monkeys);
VoiceMail(101@default,s);
Hangup();
```

**extensions.lua** (kontext `time-routing-lua`):

```lua
local function is_open()
    local t = os.date("*t")
    local minutes = t.hour * 60 + t.min
    local workday = (t.wday >= 2 and t.wday <= 6)
    return workday and minutes >= 8 * 60 and minutes < 16 * 60
end

-- uvnitř extension 200:
local forced = channel.FORCE_CLOSED:get()
if forced ~= "1" and is_open() then
    app.queue("recepce_fronta", "t", "", "", "30")
    local qs = channel.QUEUESTATUS:get()
    if qs == nil or qs == "" then
        app.hangup()
        return
    end
end
app.playback("tt-monkeys")
app.voicemail("101@default", "s")
app.hangup()
```

V `extensions.conf` je pro Lua kontext jen `[time-routing-lua]` s řádkem `switch => Lua`. Celá logika je v `extensions.lua`.

### 3.7 Nasazení

```
sudo cp src/extensions.conf src/extensions.ael src/extensions.lua /etc/asterisk/
sudo asterisk -rx "dialplan reload"
sudo asterisk -rx "ael reload"
sudo asterisk -rx "module reload pbx_lua.so"
```

## 4. Srovnání jazyků (podle zkušeností z projektu)

| Vlastnost | `extensions.conf` | `extensions.ael` | `extensions.lua` |
|---|---|---|---|
| Styl zápisu | sekvence priorit, návěští, `Goto` | bloky `{ }`, `if`, `ifTime` | funkce v Lua |
| Časová podmínka | `GotoIfTime` + návěští | `ifTime` blok | vlastní kód (`os.date`) |
| Větvení | přes návěští a skoky | strukturované `if` | běžné `if` |
| Po kompilaci | 10 priorit (`dialplan show`) | 15 priorit, kompilátor přidal pomocné `GotoIf` a `NoOp("Finish ...")` | `dialplan show` ukáže jen `Alt. Switch => 'Lua/'` |
| Výpis v `dialplan show` | čísla řádků zdrojového souboru | označeno `[pbx_ael]` | funkce se nevypisují |
| Průběh v logu | priority 1, 2, 3 ... | priority 1, 2, 3 ... (vygenerované) | každá aplikace jako priorita 1 (`[200@time-routing-lua:1]`) |
| Reload | `dialplan reload` | `ael reload` | `module reload pbx_lua.so` |
| Závislosti | žádné | modul `pbx_ael` | modul `pbx_lua` + `switch => Lua` v `extensions.conf` |
| Ladění | snadné, `dialplan show` odpovídá zdroji | střední, vygenerované priority se liší od zdroje | těžší, dialplan nejde vypsat |

## 5. Důkazový balíček

### 5.1 Repozitář

Průběh práce je v historii commitů tohoto repozitáře (`git log`). Každý testovací log a každá úprava dokumentace je samostatný commit.

### 5.2 Logy

Složka [`docs/logs/`](docs/logs/):

| Soubor | Obsah | Stav |
|---|---|---|
| [`dialplan_conf.log`](docs/logs/dialplan_conf.log) | `dialplan show time-routing-conf` (10 priorit) | ✅ |
| [`dialplan_ael.log`](docs/logs/dialplan_ael.log) | `dialplan show time-routing-ael` (15 priorit) | ✅ |
| [`dialplan_lua.log`](docs/logs/dialplan_lua.log) | `dialplan show time-routing-lua` (u Lua je vidět jen `Alt. Switch => 'Lua/'`, funkce se nevypisují) | ✅ |
| [`test_conf_open_noanswer.log`](docs/logs/test_conf_open_noanswer.log) | hovor na 200, OTEVŘENO, nikdo nezvedl: fronta, `tt-monkeys`, voicemail | ✅ |
| [`test_ael_open_noanswer.log`](docs/logs/test_ael_open_noanswer.log) | hovor na 210, OTEVŘENO, nikdo nezvedl: fronta, `tt-monkeys`, voicemail | ✅ |
| [`test_lua_open_noanswer.log`](docs/logs/test_lua_open_noanswer.log) | hovor na 220, OTEVŘENO, nikdo nezvedl: fronta, `tt-monkeys`, voicemail | ✅ |
| [`test_conf_open_answered.log`](docs/logs/test_conf_open_answered.log) | hovor na 200, OTEVŘENO, 101 zvedne; po zavěšení bez hlášky a bez voicemailu | ✅ |
| [`test_ael_open_answered.log`](docs/logs/test_ael_open_answered.log) | hovor na 210, OTEVŘENO, 101 zvedne; po zavěšení bez hlášky a bez voicemailu | ✅ |
| [`test_lua_open_answered.log`](docs/logs/test_lua_open_answered.log) | hovor na 220, OTEVŘENO, 101 zvedne; po zavěšení bez hlášky a bez voicemailu | ✅ |
| [`test_conf_closed.log`](docs/logs/test_conf_closed.log) | hovor na 200, ZAVŘENO (`FORCE_CLOSED 1`): bez fronty, `tt-monkeys`, voicemail | ✅ |
| [`test_ael_closed.log`](docs/logs/test_ael_closed.log) | hovor na 210, ZAVŘENO (`FORCE_CLOSED 1`): bez fronty, `tt-monkeys`, voicemail | ✅ |
| [`test_lua_closed.log`](docs/logs/test_lua_closed.log) | hovor na 220, ZAVŘENO (`FORCE_CLOSED 1`): bez fronty, `tt-monkeys`, voicemail | ✅ |
| [`voicemail_inbox.log`](docs/logs/voicemail_inbox.log) | výpis zpráv v INBOX linky 101 | ✅ |

Co v logech hledat:

- **Nikdo nezvedl:** `Queue` → `Nobody picked up in 15000 ms` a `10000 ms` → `Playback(tt-monkeys)` → `VoiceMail` → `Recording the message`.
- **Zvednuto:** v logu je řádek s `answered` (101 hovor zvedla); po zavěšení se neobjeví `tt-monkeys` ani `VoiceMail`.
- **Zavřeno:** v logu není `Queue`; hovor jde rovnou na `Playback(tt-monkeys)` → `VoiceMail` → `Recording the message`.

### 5.3 Tabulka testů

Volá se z linky 102. ✅ = doloženo logem.

| Scénář | 200 (conf) | 210 (AEL) | 220 (Lua) |
|---|---|---|---|
| OTEVŘENO, nikdo nezvedne → hláška + voicemail | ✅ | ✅ | ✅ |
| OTEVŘENO, 101 zvedne → hovor se spojí, po zavěšení bez hlášky | ✅ | ✅ | ✅ |
| ZAVŘENO (`FORCE_CLOSED 1`) → hláška + voicemail | ✅ | ✅ | ✅ |

Výsledky kontrolních příkazů nad logy (`grep -c`):

| Kontrola | conf | AEL | Lua |
|---|---|---|---|
| zvednuto: řádek `answered` | 1 | 1 | 1 |
| zvednuto: `tt-monkeys` | 0 | 0 | 0 |
| zvednuto: `voicemail` | 0 | 0 | 0 |
| zavřeno: `queue(` | 0 | 0 | 0 |
| zavřeno: `Recording the message` | 1 | 1 | 1 |

### 5.4 Demo video

DOPLŇ ODKAZ NA VIDEO (max. 3 minuty).

## 6. Vlastní názor a přínos

*(Koncept — uprav vlastními slovy podle toho, jak to vidíš ty.)*

- Pro jednoduchou logiku jako je tato je nejpřímočařejší **`extensions.conf`**: žádné závislosti a výpis dialplanu odpovídá zdroji. Při složitějším větvení ale roste množství návěští a skoků.
- **AEL** je čitelnější díky blokům a `if`/`ifTime`. Je ale nutné počítat s tím, že kompilátor generuje vlastní priority (15 místo 10), takže výpis v CLI nesedí na zdroj řádek po řádku.
- **Lua** nabízí nejvíc volnosti (vlastní funkce, běžný jazyk), ale hůř se ladí: `dialplan show` funkce nevypíše a v logu je každá aplikace jako priorita 1. Vyžaduje také modul `pbx_lua` a `switch => Lua`.
- Praktickým přínosem projektu je **testovací přepínač `FORCE_CLOSED`**, který umožňuje ověřit větev ZAVŘENO bez úpravy souborů a bez čekání na konec pracovní doby, a **dispatcher** (200/210/220), který dovoluje porovnat všechny tři implementace na stejné ústředně.
- Při práci se ukázalo, že kontexty musí být oddělené: společný kontext vedl k chybám `already in use` a k promíchanému výpisu dialplanu.

## 7. Závěr

Ve všech třech dialplan jazycích byla implementována stejná funkce: časově podmíněné směrování s frontou a hlasovou schránkou. Po oddělení kontextů fungují všechny tři implementace vedle sebe. Všechny tři scénáře (otevřeno bez zvednutí, otevřeno se zvednutím, zavřeno) jsou doloženy logy pro všechny tři implementace (viz tabulka testů).

Z porovnání vyplývá, že volba jazyka záleží hlavně na složitosti logiky a na tom, jak snadno má být dialplan ladit a udržovat.

## 8. Reference

1. Asterisk Documentation: Dialplan, Asterisk Extension Language (AEL) a aplikace `GotoIfTime`, `Queue`, `VoiceMail`, `VoiceMailMain`. https://docs.asterisk.org
2. Asterisk Documentation: Lua dialplan (modul `pbx_lua`). https://docs.asterisk.org
3. Zadání semestrálního projektu VoIP I, FEI VŠB-TU Ostrava.
