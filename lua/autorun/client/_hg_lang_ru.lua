-- Fractured: simple Russian translation (Settings > UI > Language).
--
-- Kept deliberately simple: one dictionary of English phrases -> Russian.
-- When Russian is on, every piece of text that goes through draw.SimpleText,
-- draw.SimpleTextOutlined, draw.DrawText, surface.DrawText / GetTextSize,
-- Panel:SetText / SetTooltip and the settings/pause menu decode effect
-- (hg.settingsUI.NewScramble) is looked up; a match is swapped, anything
-- else is drawn as it was. Player names, chat and typed text are never
-- touched (text entries are skipped; only whole known phrases match).
--
-- Matching ignores case and keeps the original's casing style
-- ("SETTINGS" -> "НАСТРОЙКИ", "Settings" -> "Настройки"), and tolerates a
-- trailing ":" or "...".
--
-- Adding a phrase: put it in DICT below, key in lower case.
-- cvar: hg_language 0 = English, 1 = Russian (applies to newly drawn text at
-- once; menus that were already open pick it up when reopened).
-- test: hg_lang_test <text>  prints what a phrase becomes.

hg = hg or {}

local hg_language = CreateClientConVar("hg_language", "0", true, false, "Interface language: 0 = English, 1 = Russian", 0, 1)

local DICT = {
	-- pause menu
	["return"] = "Назад",
	["appearance"] = "Внешность",
	["settings"] = "Настройки",
	["achievements"] = "Достижения",
	["player stats"] = "Статистика",
	["discoveries"] = "Открытия",
	["skills"] = "Навыки",
	["loadout"] = "Снаряжение",
	["credits"] = "Авторы",
	["main menu"] = "Главное меню",
	["disconnect"] = "Отключиться",
	["resume"] = "Продолжить",

	-- settings menu
	["search settings"] = "Поиск настроек",
	["tune the game to your liking. changes apply instantly."] = "Настройте игру под себя. Изменения применяются сразу.",
	["gameplay"] = "Игровой процесс",
	["view"] = "Камера",
	["weapons"] = "Оружие",
	["blood"] = "Кровь",
	["sound"] = "Звук",
	["ui"] = "Интерфейс",
	["optimization"] = "Оптимизация",
	["server-side settings"] = "Настройки сервера",
	["debug"] = "Отладка",
	["language"] = "Язык",
	["interface language. russian translates the whole interface: menus, hud, weapons, items and thoughts."] = "Язык интерфейса. Русский переводит весь интерфейс: меню, HUD, оружие, предметы и мысли.",
	["english"] = "English",
	["russian"] = "Русский",
	["on"] = "Вкл",
	["off"] = "Выкл",
	["enabled"] = "Включено",
	["disabled"] = "Выключено",

	-- settings options
	["old notifications"] = "Старые уведомления",
	["enable cheats"] = "Включить читы",
	["show thoughts"] = "Показывать мысли",
	["new thoughts"] = "Новые мысли",
	["show hints"] = "Показывать подсказки",
	["center weapon in fake"] = "Оружие по центру в рэгдолле",
	["death fade out"] = "Затемнение при смерти",
	["death screen"] = "Экран смерти",
	["cracked glass"] = "Разбитое стекло",
	["text"] = "Текст",
	["tough npcs"] = "Крепкие NPC",
	["thirdperson (wip)"] = "Вид от третьего лица (WIP)",
	["legacy camera"] = "Старая камера",
	["ragdoll combat mode"] = "Бой в рэгдолле",
	["movement stamina debuff"] = "Штраф выносливости при движении",
	["furcity"] = "Furcity",
	["heal & food animations"] = "Анимации лечения и еды",
	["sling system"] = "Система ремней",
	["show weapon hitpos"] = "Показывать точку попадания",
	["show hitboxes"] = "Показывать хитбоксы",
	["potato pc mode"] = "Режим слабого ПК",
	["animations draw distance"] = "Дальность отрисовки анимаций",
	["animations fps"] = "FPS анимаций",
	["attachment draw distance"] = "Дальность отрисовки обвесов",
	["maximum smoke trails"] = "Максимум дымовых следов",
	["tpik render distance"] = "Дальность отрисовки TPIK",
	["blood draw distance"] = "Дальность отрисовки крови",
	["blood fps"] = "FPS крови",
	["old blood"] = "Старая кровь",
	["set custom font"] = "Свой шрифт",
	["round end cards"] = "Карточки конца раунда",
	["polaroid"] = "Полароид",
	["classic"] = "Классика",
	["card"] = "Карта",
	["shooting blur"] = "Размытие при стрельбе",
	["dynamic ammo inspect"] = "Динамический осмотр патронов",
	["scope sensitivity"] = "Чувствительность прицела",
	["first-person death"] = "Смерть от первого лица",
	["field of view"] = "Поле зрения",
	["smooth spectator camera"] = "Плавная камера наблюдателя",
	["vanilla death hud"] = "Стандартный HUD смерти",
	["gopro camera"] = "Камера GoPro",
	["new fake camera"] = "Новая камера рэгдолла",
	["lean camera mul"] = "Наклон камеры",
	["dynamic music"] = "Динамическая музыка",
	["christmas theme"] = "Новогодняя тема",
	["snow while playing"] = "Снег во время игры",
	["snow amount"] = "Количество снега",
	["overdose visuals"] = "Эффекты передозировки",

	-- scoreboard
	["playing"] = "В игре",
	["spectating"] = "Наблюдают",
	["spectate"] = "Наблюдать",
	["join the game"] = "Войти в игру",
	["mute"] = "Заглушить",
	["mute spectators"] = "Заглушить наблюдателей",
	["mute all"] = "Заглушить всех",
	["steam profile"] = "Профиль Steam",
	["copy steamid"] = "Копировать SteamID",
	["owner"] = "Владелец",
	["developer"] = "Разработчик",
	["players"] = "Игроки",
	["ping"] = "Пинг",
	["kills"] = "Убийства",
	["deaths"] = "Смерти",
	["alive"] = "Жив",
	["dead"] = "Мёртв",

	-- round end / roles
	["traitor"] = "Предатель",
	["hero"] = "Герой",
	["bystander"] = "Очевидец",
	["innocent"] = "Невиновный",
	["mvp"] = "MVP",
	["round"] = "Раунд",
	["round end"] = "Конец раунда",
	["winner"] = "Победитель",
	["time"] = "Время",
	["damage"] = "Урон",

	-- common buttons / words
	["close"] = "Закрыть",
	["apply"] = "Применить",
	["cancel"] = "Отмена",
	["back"] = "Назад",
	["save"] = "Сохранить",
	["reset"] = "Сбросить",
	["confirm"] = "Подтвердить",
	["yes"] = "Да",
	["no"] = "Нет",
	["ok"] = "ОК",
	["search"] = "Поиск",
	["select"] = "Выбрать",
	["equip"] = "Надеть",
	["buy"] = "Купить",
	["random"] = "Случайно",
	["random loadout"] = "Случайное снаряжение",
	["inventory"] = "Инвентарь",
	["health"] = "Здоровье",
	["armor"] = "Броня",
	["ammo"] = "Патроны",
	["stamina"] = "Выносливость",
	["pain"] = "Боль",
	["blood loss"] = "Кровопотеря",
	["unconscious"] = "Без сознания",
	["loading"] = "Загрузка",
	["primary"] = "Основное",
	["secondary"] = "Вторичное",
	["melee"] = "Ближний бой",
	["equipment"] = "Снаряжение",
	["attachments"] = "Обвесы",
	["you died"] = "Вы погибли",
	["you are dead"] = "Вы мертвы",
	["spectator"] = "Наблюдатель",
	["press"] = "Нажмите",

	-- admin panel (round group)
	["end round"] = "Закончить раунд",
	["respawn dead"] = "Возродить мёртвых",
	["heal everyone"] = "Вылечить всех",
	["clean up map"] = "Очистить карту",
	["clear decals"] = "Убрать декали",
	["bring everyone"] = "Телепортировать всех",
	["freeze all"] = "Заморозить всех",
	["unfreeze all"] = "Разморозить всех",
	["strip everyone"] = "Обезоружить всех",
	["kill everyone"] = "Убить всех",
	["unmute all"] = "Включить звук всем",
	["restart map"] = "Перезапустить карту",
	["kick"] = "Кикнуть",
	["ban"] = "Забанить",
	["reason"] = "Причина",

	-- fractured: more coverage (loadouts, HUD, minigames, modes)
	["default presets"] = "Стандартные наборы",
	["custom presets"] = "Свои наборы",
	["+ save current as preset"] = "+ Сохранить текущий набор",
	["load"] = "Загрузить",
	["randomise: on"] = "Случайно: Вкл",
	["randomise: off"] = "Случайно: Выкл",
	["equipped"] = "Надето",
	["locked"] = "Закрыто",
	["owned"] = "Куплено",
	["unlocked"] = "Открыто",
	["skillset"] = "Навыки",
	["skillsets"] = "Наборы навыков",
	["items"] = "Предметы",
	["points"] = "Очки",
	["no description available."] = "Описание отсутствует.",
	["undiscovered"] = "Не изучено",
	["inspect to learn more"] = "Осмотрите, чтобы узнать больше",
	["pick it up to learn more"] = "Подберите, чтобы узнать больше",
	-- grounded weapon info box
	["calibre"] = "Калибр",
	["magazine"] = "Магазин",
	["weight"] = "Вес",
	["kg"] = "кг",
	["cutting"] = "режущий",
	["blunt"] = "тупой",
	-- inspect
	["inspecting"] = "Осмотр",
	["notes"] = "Заметки",
	["sight"] = "Прицел",
	["mount"] = "Крепление",
	["barrel"] = "Ствол",
	["grip"] = "Рукоять",
	["underbarrel"] = "Подствольное",
	-- loadout editor
	["conflict"] = "Конфликт",
	["detect chemicals in the air. immune to poisons and cyanide."] = "Чувствует химикаты в воздухе. Невосприимчив к ядам и цианиду.",
	-- armour on the floor
	["body armour"] = "Бронежилет",
	["helmet"] = "Шлем",
	["protection"] = "Защита",
	["e to wear"] = "E - надеть",
	["face"] = "Лицо",
	["ears"] = "Уши",
	["legs"] = "Ноги",
	-- loot screen
	["only assassins can quick take"] = "Быстро брать могут только ассасины",
	["better gun control and more endurance. can quick take loot with right click."] = "Лучший контроль оружия и больше выносливости. Может быстро брать лут правой кнопкой мыши.",
	["your pockets"] = "Ваши карманы",
	["container"] = "Контейнер",
	["someone"] = "Кто-то",
	["item"] = "предмет",
	["items"] = "предметов",
	["found"] = "найдено",
	["hold"] = "ДЕРЖИТЕ",
	["you already wear something there"] = "Там уже что-то надето",
	["can't put that here"] = "Сюда это не положить",
	["release to take"] = "Отпустите, чтобы взять",
	["release to put in"] = "Отпустите, чтобы положить",
	["hold ? to search"] = "Держите ?, чтобы обыскать",
	["drag to take"] = "Перетащите, чтобы взять",
	["rmb quick take"] = "ПКМ - быстро взять",
	["drag to put in"] = "Перетащите, чтобы положить",
	["rmb quick put"] = "ПКМ - быстро положить",
	["r to close"] = "R - закрыть",
	["reloading"] = "Перезарядка",
	["mag"] = "МАГ",
	["mags"] = "МАГИ",
	["loose"] = "РОССЫПЬ",
	["empty"] = "Пусто",
	["full"] = "Полный",
	["nearly full"] = "Почти полный",
	["about half"] = "Примерно половина",
	["almost empty"] = "Почти пусто",
	["dress the wound"] = "Перевяжите рану",
	["drag the roll around the limb"] = "Ведите бинт вокруг конечности",
	["wrapping"] = "Перевязка",
	["lost your grip"] = "Бинт выскользнул",
	["your hands are shaking"] = "Ваши руки дрожат",
	["hide and seek"] = "Прятки",
	["hide"] = "Прячьтесь",
	["seeker"] = "Искатель",
	["lead seeker"] = "Главный искатель",
	["hider"] = "Прячущийся",
	["you are a seeker"] = "Вы — искатель",
	["you are the lead seeker"] = "Вы — главный искатель",
	["they are hiding."] = "Они прячутся.",
	["get ready"] = "Приготовьтесь",
	["choose your weapon"] = "Выберите оружие",
	["click to select"] = "Нажмите, чтобы выбрать",
	["selected"] = "Выбрано",
	["the seekers come in"] = "Искатели выйдут через",
	["the seekers are here."] = "Искатели здесь.",
	["the hiders survived"] = "Прячущиеся выжили",
	["the hiders survived."] = "Прячущиеся выжили.",
	["the seekers win"] = "Искатели победили",
	["the seekers found everyone."] = "Искатели нашли всех.",
	["nobody made it"] = "Никто не выжил",
	["nobody made it."] = "Никто не выжил.",
	["your team won"] = "Ваша команда победила",
	["your team lost"] = "Ваша команда проиграла",
	["get behind them to execute"] = "Зайдите сзади, чтобы казнить",
	["hold your melee weapon to execute"] = "Возьмите оружие ближнего боя, чтобы казнить",
	["unlocked!"] = "Открыто!",
	["commands..."] = "Команды...",
	["player stats..."] = "Статистика игроков...",
	["mode queue..."] = "Очередь режимов...",
	["reroll queue"] = "Перемешать очередь",
	["refresh"] = "Обновить",
	["revert"] = "Отменить",
	["clear"] = "Очистить",
	["save record"] = "Сохранить запись",
	["level"] = "Уровень",
	["karma"] = "Карма",
	["achievements"] = "Достижения",
	["new round"] = "Новый раунд",
	["round duration"] = "Длительность раунда",
	["casualties"] = "Потери",
	["damage dealt"] = "Нанесено урона",
	["damage received"] = "Получено урона",
	["most kills"] = "Больше всего убийств",
	["there was no traitor"] = "Предателя не было",
	["nobody made it out"] = "Никто не выбрался",
	["the traitor took their own life"] = "Предатель покончил с собой",
	["thoughts"] = "Мысли",
	["hints"] = "Подсказки",
	["head nuggets"] = "Ошмётки головы",
	["eye clouding"] = "Помутнение глаз",
}

-- Phrases with a number / name inside: Lua patterns over the lower-cased text,
-- %1.. are the captures (put back as they were, not lower-cased).
local PATTERNS = {
	{ "^you go in (.+)$", "Вы выходите через %1" },
	{ "^layer (%d+) of (%d+)$", "Слой %1 из %2" },
	{ "^(%d+)%% left$", "Осталось %1%%" },
	{ "^ran: (.+)$", "Выполнено: %1" },
	{ "^copied: (.+)$", "Скопировано: %1" },
	{ "^still hidden: (.+)$", "Всё ещё прячутся: %1" },
	{ "^(%d+) hiders still hidden$", "Всё ещё прячутся: %1" },
	{ "^most found: (.+)$", "Больше всего нашёл: %1" },
	{ "^round duration = (.+)$", "Длительность раунда = %1" },
	{ "^casualties = (.+)$", "Потери = %1" },
	{ "^damage dealt = (.+)$", "Нанесено урона = %1" },
	{ "^damage received = (.+)$", "Получено урона = %1" },
	{ "^most kills: (.+)$", "Больше всего убийств: %1" },
	{ "^(.+) is over$", "%1: конец" },
	{ "^(.+) survived$", "%1 выжили" },
	{ "^(.+) was the last one standing$", "%1 остался последним" },
	{ "^(%d+) pts$", "%1 очк." },
	{ "^level (%d+)$", "Уровень %1" },
	{ "^lv (%d+)$", "ур. %1" },
	-- the skill tree (true: what is caught is a word of ours and translated as well)
	{ "^(%a+) pass$", "%1: допуск", true },
	{ "^(%a+) tier (%d)$", "%1, ступень %2", true },
	{ "^a checkpoint%. opens the way to the (%a+), one of the strongest roles%.$", "Допуск. Открывает путь к профессии «%1», одной из сильнейших.", true },
	{ "^ability (%d+)%%$", "Способность %1%%" },
	{ "^(%d+) abilities on, (%d+)%% each%.$", "Включено способностей: %1, по %2%% каждая." },
	{ "^also tier (%d): (.+)$", "Ещё ступень %1: %2", true },
	{ "^([%d.,%s]+) fracture%$ to spend$", "%1 Fracture$ на счету" },
	{ "^([%d.,%s]+) fracture%$$", "%1 Fracture$" },
	{ "^you are (%d+)$", "у тебя %1" },
	{ "^you have ([%d.,]+)$", "у тебя %1" },
	{ "^what (.+) has done so far$", "Что успел сделать %1" },
	{ "^what (.+) did before all this$", "Кем был %1 до всего этого" },
	{ "^unlock (%S+) first%.$", "Сначала открой %1.", true },
	{ "^unlock the (%a+) base first%.$", "Сначала изучи профессию «%1».", true },
	{ "^requires level (%d+)%.$", "Нужен уровень %1." },
	{ "^requires (%d+) fracture%$%.$", "Нужно %1 Fracture$." },
	{ "^(%d+) to go until level (%d+)$", "Ещё %1 до уровня %2" },
}
-- position-capture version of each pattern: "(x)" -> "()(x)()"
for _, p in ipairs(PATTERNS) do
	p.pos = string.gsub(p[1], "%b()", function(c) return "()" .. c .. "()" end)
end

---------------------------------------------------------------------------
-- Cyrillic-aware casing (string.upper/lower only handle ASCII)
---------------------------------------------------------------------------
local function UpperCode(c)
	if c >= 0x430 and c <= 0x44F then return c - 0x20 end -- а-я
	if c == 0x451 then return 0x401 end                    -- ё
	if c >= 97 and c <= 122 then return c - 32 end
	return c
end
local function LowerCode(c)
	if c >= 0x410 and c <= 0x42F then return c + 0x20 end
	if c == 0x401 then return 0x451 end
	if c >= 65 and c <= 90 then return c + 32 end
	return c
end
local function MapCase(s, fn, firstOnly)
	local out, first = {}, true
	for _, c in utf8.codes(s) do
		out[#out + 1] = utf8.char((first or not firstOnly) and fn(c) or c)
		first = false
	end
	return table.concat(out)
end

---------------------------------------------------------------------------
-- lookup
---------------------------------------------------------------------------
local ru = hg_language:GetInt() == 1
local cache, cacheN = {}, 0
local NONE = false

local Compute
function Compute(s)
	local key = string.lower(string.Trim(s))
	local suffix = ""
	-- hg.LangExtra: the generated dictionary (_hg_lang_ru_extra.lua)
	local EXTRA = hg.LangExtra or {}
	local tr = DICT[key] or EXTRA[key]
	if not tr then
		local base, suf = string.match(key, "^(.-)%s*([:%.…!?]+)$")
		if base and (DICT[base] or EXTRA[base]) then
			tr, suffix = DICT[base] or EXTRA[base], suf
		end
	end
	if not tr then
		-- phrases with numbers / names in them; the captures come from the
		-- original text so names keep their own spelling
		-- string.lower only changes ASCII bytes, so positions in key and in the
		-- trimmed original line up: match with position captures on key, then
		-- cut the captured text out of the original
		local orig = string.Trim(s)
		for _, p in ipairs(PATTERNS) do
			local r = { string.match(key, p.pos) }
			if r[1] ~= nil then
				local caps = {}
				for i = 1, #r / 3 do
					caps[i] = string.sub(orig, r[(i - 1) * 3 + 1], r[(i - 1) * 3 + 3] - 1)
					if p[3] and hg.L then caps[i] = hg.L(caps[i]) end
				end
				tr = string.gsub(p[2], "%%(%d)", function(n) return caps[tonumber(n)] or "" end)
				tr = string.gsub(tr, "%%%%", "%%")
				break
			end
		end
	end
	if not tr and hg.LangPrefix then
		-- "Commander set: " .. name and the like: a known start, then the
		-- rest of the original as it was (names keep their spelling)
		local orig = string.Trim(s)
		for _, p in ipairs(hg.LangPrefix) do
			local pk = p[1]
			-- a prefix ending in a letter or digit must end on a word
			-- boundary ("kill" must not eat the start of "killer")
			if #key > #pk and string.sub(key, 1, #pk) == pk
				and (not string.find(pk, "[%w]$") or string.find(key, "^%s", #pk + 1)) then
				local rest = string.Trim(string.sub(orig, #pk + 1))
				local r2 = hg.L and hg.L(rest) or rest -- the rest may be known too
				tr = p[2] .. r2
				break
			end
		end
	end
	-- a text of several lines: each on its own
	if not tr and string.find(s, "\n", 1, true) then
		local any = false
		local out = string.gsub(s, "[^\n]+", function(line)
			local t = Compute(line)
			if t then any = true return t end
		end)
		return any and out or NONE
	end
	if not tr then return NONE end

	-- keep the source's casing style
	if not string.find(s, "%l") and string.find(s, "%u") then
		tr = MapCase(tr, UpperCode)
	elseif string.find(s, "^%s*%l") then
		tr = MapCase(tr, LowerCode, true)
	end
	return tr .. suffix
end

-- Furcity, per player (Settings > UI > Furcity): every piece of text on YOUR
-- screen goes through hg.FurrifyPhrase, and the server furrifies your chat for
-- everyone (sv_comunication.lua reads this userinfo cvar). FurrifyPhrase is
-- random, so each string is furrified once and cached - it doesn't flicker.
local hg_furcity_cl = CreateClientConVar("hg_furcity_cl", "0", true, true, "Furcity for yourself: all text furrified, and your chat furrified for everyone", 0, 1)
local fur = hg_furcity_cl:GetBool()

local function L(s)
	if (not ru and not fur) or type(s) ~= "string" or s == "" then return s end
	local hit = cache[s]
	if hit == nil then
		local res = s
		if ru then
			local ok, tr = pcall(Compute, s)
			if ok and tr then res = tr end
		end
		if fur and hg.FurrifyPhrase and string.find(res, "%a") then
			local ok, f = pcall(hg.FurrifyPhrase, res)
			if ok and isstring(f) then res = f end
		end
		hit = res ~= s and res or NONE
		if cacheN > 8000 then cache, cacheN = {}, 0 end -- dynamic text (timers, numbers) can't grow it forever
		cache[s] = hit
		cacheN = cacheN + 1
	end
	return hit or s
end
hg.L = L
-- translation only (no furcity): for text that is translated once up front,
-- e.g. notifications, which type themselves out letter by letter and so can
-- never match the dictionary while they are being drawn
function hg.LangTranslate(s)
	if not ru or type(s) ~= "string" or s == "" then return s end
	local ok, tr = pcall(Compute, s)
	return ok and tr or s
end
hg.LangDict = DICT
-- the generated dictionary calls this once it has loaded
function hg.LangReset() cache, cacheN = {}, 0 end

cvars.AddChangeCallback("hg_language", function(_, _, new)
	ru = tonumber(new) == 1
	cache, cacheN = {}, 0
end, "hg_lang_ru")
cvars.AddChangeCallback("hg_furcity_cl", function(_, _, new)
	fur = tonumber(new) == 1
	cache, cacheN = {}, 0
end, "hg_lang_fur")

---------------------------------------------------------------------------
-- wrap the text functions (once, even on a lua refresh)
---------------------------------------------------------------------------
if not hg.LangWrapped then
	hg.LangWrapped = true

	local d_SimpleText, d_SimpleTextOutlined, d_DrawText = draw.SimpleText, draw.SimpleTextOutlined, draw.DrawText
	local s_DrawText, s_GetTextSize = surface.DrawText, surface.GetTextSize

	draw.SimpleText = function(text, ...) return d_SimpleText(hg.L(text), ...) end
	draw.SimpleTextOutlined = function(text, ...) return d_SimpleTextOutlined(hg.L(text), ...) end
	draw.DrawText = function(text, ...) return d_DrawText(hg.L(text), ...) end
	surface.DrawText = function(text, ...) return s_DrawText(hg.L(text), ...) end
	-- measured widths must match what is drawn
	surface.GetTextSize = function(text, ...) return s_GetTextSize(hg.L(text), ...) end

	local PANEL = FindMetaTable("Panel")
	local p_SetText, p_SetTooltip = PANEL.SetText, PANEL.SetTooltip
	PANEL.SetText = function(self, text, ...)
		-- typed / editable text is the player's, never translate it
		if isstring(text) and self.GetClassName then
			local cls = self:GetClassName()
			if cls ~= "TextEntry" and cls ~= "RichText" then text = hg.L(text) end
		end
		return p_SetText(self, text, ...)
	end
	if p_SetTooltip then
		PANEL.SetTooltip = function(self, text, ...) return p_SetTooltip(self, hg.L(text), ...) end
	end

	-- fractured: hint boxes are markup ("<font=..>Text</font>"), which never
	-- goes through the functions above; translate each run of plain text
	-- between the tags. Each line is looked up on its own.
	if markup and markup.Parse then
		local m_Parse = markup.Parse
		markup.Parse = function(text, ...)
			if isstring(text) and hg.L then
				-- only text after a ">" (or at the start) is plain text; what is
				-- inside "<...>" is a tag and is left alone
				text = string.sub(string.gsub(">" .. text, ">([^<]+)", function(run)
					return ">" .. string.gsub(run, "[^\n]+", function(line) return hg.L(line) end)
				end), 2)
			end
			return m_Parse(text, ...)
		end
	end
end

---------------------------------------------------------------------------
-- settings entry
---------------------------------------------------------------------------
local function Register()
	if not (hg.settings and hg.settings.Add) then return false end
	hg.settings:Add({ category = "UI", convar = "hg_language", title = "Language",
		desc = "Interface language. Russian translates the whole interface: menus, HUD, weapons, items and thoughts.",
		type = "choice", min = 0, max = 1, choices = { { 0, "English" }, { 1, "Русский" } }, order = -1 })
	hg.settings:Add({ category = "UI", convar = "hg_furcity_cl", title = "Furcity",
		desc = "Furrifies all text on your screen, and your chat messages for everyone. Only affects you.",
		type = "bool", order = 0 })
	return true
end
if not Register() then
	hook.Add("InitPostEntity", "HG_LangSettings", function() Register() end)
	timer.Simple(2, Register)
end

concommand.Add("hg_lang_test", function(_, _, _, argStr)
	local was = ru
	ru = true
	print(argStr, "->", L(argStr))
	ru = was
end)
