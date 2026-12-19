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
	["interface language. russian translates the menus and hud; some text stays in english."] = "Язык интерфейса. Русский переводит меню и HUD; часть текста остаётся на английском.",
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
}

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

local function Compute(s)
	local key = string.lower(string.Trim(s))
	local suffix = ""
	local tr = DICT[key]
	if not tr then
		local base, suf = string.match(key, "^(.-)%s*([:%.…]+)$")
		if base and DICT[base] then
			tr, suffix = DICT[base], suf
		end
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
hg.LangDict = DICT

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
end

---------------------------------------------------------------------------
-- settings entry
---------------------------------------------------------------------------
local function Register()
	if not (hg.settings and hg.settings.Add) then return false end
	hg.settings:Add({ category = "UI", convar = "hg_language", title = "Language",
		desc = "Interface language. Russian translates the menus and HUD; some text stays in English.",
		type = "choice", min = 0, max = 1, choices = { { 0, "English" }, { 1, "Русский" } }, order = -1 })
	hg.settings:Add({ category = "UI", convar = "hg_furcity_cl", title = "Furcity",
		desc = "Furrifies all text on your screen, and your chat messages for everyone. Only affects you.",
		type = "bool", order = 0 })
	return true
end
if not Register() then
	hook.Add("InitPostEntity", "HG_LangSettings", Register)
	timer.Simple(2, Register)
end

concommand.Add("hg_lang_test", function(_, _, _, argStr)
	local was = ru
	ru = true
	print(argStr, "->", L(argStr))
	ru = was
end)
