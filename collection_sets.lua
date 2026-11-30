script_name("Arizona Collection Sets")
script_author("AI Helper")
script_version("7.4.4-AUTOUPDATE-LUAC")

local SCRIPT_VERSION = "7.4.4"
-- Для скомпилированного файла укажи путь к .luac в репозитории (например: .../main/collection_sets.luac)
local REMOTE_SCRIPT_URL = "https://raw.githubusercontent.com/nismo-hub/arizona-csets-prices/main/collection_sets.lua"

local imgui = require("mimgui")
local encoding = require("encoding")
local ffi = require("ffi")
local inicfg = require("inicfg")

encoding.default = "CP1251"
local u8 = encoding.UTF8

local PRICES_URL = "https://script.google.com/macros/s/AKfycbw7Jf0smYQ7hWcJClkcdwMeGZG6ZtB3fuom9oUAVVWc-Sg3oMWR1cHKUFfDn8r1KaNC9w/exec"
local pricesCachePath = getWorkingDirectory() .. "\\config\\csets_prices.json"
local pricesTempPath = getWorkingDirectory() .. "\\config\\csets_prices_tmp.json"

-- Источник иконок на GitHub через jsDelivr CDN
local ICONS_CDN_BASE = "https://cdn.jsdelivr.net/gh/nismo-hub/arizona-csets-prices@main/"
local ICONS_SUBDIR = "" -- Если файлы лежат в папке csets/, укажи "csets/"
local tempIconsDir = (os.getenv("TEMP") or (getWorkingDirectory() .. "\\config")) .. "\\csets_tex_tmp\\"

local renderWindow = imgui.new.bool(false)
local activeWorkspaceTab = 1 -- 1: Конструктор, 2: Таблица цен

local tableSetIndex = 1
local tableSearchBuffer = imgui.new.char[128]()
local tableScrollTarget = nil
local tableSelectedPartIndex = 1

local selectedSetIndex = 1
local selectedPartIndex = 1
local inspectorTab = 1
local searchBuffer = imgui.new.char[128]()
local partTextures = {}
local texLoading = {}
local texFailed = {}

local partRatings = {}
local partEnabled = {}
local partRatingBuffers = {}
local remoteRatingPrices = {}
local priceSyncStatus = "Нет данных"
local isSyncingPrices = false

local autoUpdateStatus = "Ожидание"
local isCheckingUpdate = false

-- Список элементов внутри вкладки "Таблица цен" для подсчёта суммы набора
local tableCollectionItems = {}

local calcPunkDays = imgui.new.int(1)
local calcPunkPaint = imgui.new.int(0)

local devilSalaryInput = imgui.new.int(1000000)
local devilTicketMult = imgui.new.int(1)
local devilHoursPerDay = imgui.new.int(6)
local shadowMoonEnabled = imgui.new.bool(true)
local shadowMoonColorMatch = {
    imgui.new.bool(false),
    imgui.new.bool(false),
    imgui.new.bool(false),
    imgui.new.bool(false),
    imgui.new.bool(false),
    imgui.new.bool(false),
}

local devilGangChainEnabled = imgui.new.bool(false)
local devilVeteranCertEnabled = imgui.new.bool(false)
local devilHotelEnabled = imgui.new.bool(false)
local devilSpaceHouseEnabled = imgui.new.bool(false)

local devilGuardOptions = {
    { pct = 0,  label = "Нет (0%)" },
    { pct = 10, label = "+10%" },
    { pct = 15, label = "+15%" },
    { pct = 20, label = "+20%" },
    { pct = 25, label = "+25%" },
    { pct = 11, label = "+11%" },
    { pct = 16, label = "+16%" },
    { pct = 21, label = "+21%" },
    { pct = 26, label = "+26%" },
    { pct = 12, label = "+12%" },
    { pct = 17, label = "+17%" },
    { pct = 23, label = "+23%" },
    { pct = 29, label = "+29%" },
    { pct = 18, label = "+18%" },
    { pct = 23, label = "+23% (вар. 2)" },
    { pct = 29, label = "+29% (вар. 2)" },
    { pct = 35, label = "+35%" }
}
local devilGuardIndex = imgui.new.int(0)
local devilGuardComboItems = nil
local devilGuardComboRefs = {}

local function initGuardComboItems()
    local count = #devilGuardOptions
    devilGuardComboRefs = {}
    local ptrArray = imgui.new["const char*"][count]()
    for i, opt in ipairs(devilGuardOptions) do
        local encoded = u8(opt.label)
        devilGuardComboRefs[i] = encoded
        ptrArray[i - 1] = encoded
    end
    devilGuardComboItems = ptrArray
end

local iniFileName = "csets_v4.ini"
local iniData = inicfg.load({
    parts = {},
    settings = {}
}, iniFileName)

local shadowMoonColorParts = {
    { id = 1, label = "1 - руки", def = 1, regen = 7, dmg = 1, crit = 0, hp = 11, armor = 10, stun = 0, antiStun = 1, gangSalaryPct = 71, codeRewardPct = 20, paydayMat = 50, paydayDiv = 1 },
    { id = 2, label = "2 - обувь", def = 0, regen = 3, dmg = 0, crit = 1, hp = 8, armor = 8, stun = 0, antiStun = 1, gangSalaryPct = 51, codeRewardPct = 25, paydayMat = 75, paydayDiv = 1 },
    { id = 3, label = "3 - капюшон", def = 1, regen = 4, dmg = 0, crit = 0, hp = 9, armor = 7, stun = 1, antiStun = 1, gangSalaryPct = 51, codeRewardPct = 25, paydayMat = 50, paydayDiv = 1 },
    { id = 4, label = "4 - глаза", def = 0, regen = 7, dmg = 0, crit = 1, hp = 11, armor = 10, stun = 0, antiStun = 1, gangSalaryPct = 66, codeRewardPct = 15, paydayMat = 50, paydayDiv = 1 },
    { id = 5, label = "5 - кофта", def = 1, regen = 3, dmg = 0, crit = 0, hp = 21, armor = 15, stun = 0, antiStun = 1, gangSalaryPct = 56, codeRewardPct = 20, paydayMat = 75, paydayDiv = 1 },
    { id = 6, label = "6 - штаны", def = 0, regen = 4, dmg = 0, crit = 2, hp = 11, armor = 15, stun = 0, antiStun = 1, gangSalaryPct = 56, codeRewardPct = 15, paydayMat = 75, paydayDiv = 1 }
}

local standardRatingTiers = {
    { min = 1001, hp = 4, armor = 4, cdPct = 3, label = "1001" },
    { min = 1101, hp = 5, armor = 5, cdPct = 4, label = "1101" },
    { min = 1201, hp = 6, armor = 6, cdPct = 5, label = "1201" },
    { min = 1301, hp = 7, armor = 7, cdPct = 5, label = "1301" },
    { min = 1501, max = 2000, hp = 9, armor = 9, cdPct = 6, label = "1501-2000" }
}

local policeRatingTiers = {
    { min = 1000, salaryPct = 2, arrestPct = 4, workPct = 3, depositPct = 2, label = "1000" },
    { min = 1100, salaryPct = 3, arrestPct = 5, workPct = 5, depositPct = 3, label = "1100" },
    { min = 1200, salaryPct = 4, arrestPct = 6, workPct = 5, depositPct = 4, label = "1200" },
    { min = 1400, salaryPct = 4, arrestPct = 7, workPct = 6, depositPct = 5, label = "1400" },
    { min = 1600, salaryPct = 5, arrestPct = 8, workPct = 6, depositPct = 5, label = "1600" },
    { min = 1800, max = 2000, salaryPct = 9, arrestPct = 9, workPct = 9, depositPct = 7, label = "1800-2000" }
}

local armyRatingTiers = {
    { min = 1000, salaryPct = 3, deliveryPct = 5, workPct = 4, depositPct = 4, label = "1000" },
    { min = 1100, salaryPct = 4, deliveryPct = 5, workPct = 5, depositPct = 5, label = "1100" },
    { min = 1200, salaryPct = 5, deliveryPct = 6, workPct = 6, depositPct = 6, label = "1200" },
    { min = 1400, salaryPct = 6, deliveryPct = 7, workPct = 7, depositPct = 7, label = "1400" },
    { min = 1600, salaryPct = 7, deliveryPct = 8, workPct = 8, depositPct = 8, label = "1600" }
}

local magicRatingTiers = {
    { min = 1000, craftPct = 2, rewardsPct = 3, woodPct = 3, cratePct = 1, label = "1000" },
    { min = 1100, craftPct = 3, rewardsPct = 4, woodPct = 4, cratePct = 2, label = "1100" },
    { min = 1200, craftPct = 4, rewardsPct = 5, woodPct = 5, cratePct = 3, label = "1200" },
    { min = 1300, craftPct = 5, rewardsPct = 5, woodPct = 6, cratePct = 3, label = "1300" },
    { min = 1400, craftPct = 6, rewardsPct = 6, woodPct = 7, cratePct = 4, label = "1400" },
    { min = 1500, craftPct = 7, rewardsPct = 7, woodPct = 8, cratePct = 5, label = "1500" },
    { min = 1600, craftPct = 8, rewardsPct = 8, woodPct = 9, cratePct = 6, label = "1600" },
    { min = 1700, craftPct = 8, rewardsPct = 8, woodPct = 9, cratePct = 6, label = "1700" },
    { min = 1800, craftPct = 8, rewardsPct = 8, woodPct = 9, cratePct = 6, label = "1800" },
    { min = 1900, craftPct = 8, rewardsPct = 8, woodPct = 9, cratePct = 6, label = "1900" },
    { min = 2000, craftPct = 8, rewardsPct = 8, woodPct = 9, cratePct = 6, label = "2000" }
}

local devilRatingTiers = {
    { min = 1000, hp = 2,  gangPct = 2,   capturePct = 1, framePct = 1, label = "1000" },
    { min = 1100, hp = 4,  gangPct = 3,   capturePct = 2, framePct = 2, label = "1100" },
    { min = 1200, hp = 5,  gangPct = 4,   capturePct = 3, framePct = 3, label = "1200" },
    { min = 1300, hp = 6,  gangPct = 4.4, capturePct = 4, framePct = 4, label = "1300" },
    { min = 1400, hp = 7,  gangPct = 4.6, capturePct = 5, framePct = 5, label = "1400" },
    { min = 1500, hp = 8,  gangPct = 4.9, capturePct = 6, framePct = 6, label = "1500" },
    { min = 1600, hp = 9,  gangPct = 5,   capturePct = 7, framePct = 7, label = "1600" },
    { min = 1700, hp = 10, gangPct = 5.3, capturePct = 8, framePct = 8, label = "1700" },
    { min = 1800, hp = 11, gangPct = 5.3, capturePct = 8, framePct = 8, label = "1800" },
    { min = 1900, hp = 11, gangPct = 6,   capturePct = 9, framePct = 9, label = "1900" },
    { min = 2000, hp = 11, gangPct = 6,   capturePct = 9, framePct = 9, label = "2000" }
}

local collectionSets = {
    {
        name = "Сет мечника", setLabel = "Черный мечник", tag = "МЕЧНИК",
        calcType = "standard_rating", ratingTiers = standardRatingTiers, defaultRating = 1001,
        perks = { "Замена всех анимаций персонажа (полный сет)", "Уникальное свечение при быстром беге (полный сет)", "Удар со спины через ПКМ (-25 HP)", "Отдельные элементы: +1 защита / +1 урон / +1% удача", "Отсутствие износа" },
        parts = {
            { name = "Кинжал Черного мечника (Легендарный)", short = "Кинжал", file = "bs_dagger.png" },
            { name = "Меч Черного мечника (Легендарный)", short = "Меч", file = "bs_sword.png" },
            { name = "Наплечник Черного мечника (Легендарный)", short = "Наплечник", file = "bs_shoulder.png" },
            { name = "Обувь Черного мечника L (Легендарный)", short = "Обувь L", file = "bs_shoe_l.png" },
            { name = "Бехелит Черного мечника (Легендарный)", short = "Бехелит", file = "bs_behelit.png" },
            { name = "Рука Черного мечника (Легендарный)", short = "Рука", file = "bs_hand.png" },
            { name = "Шлем Черного мечника (Легендарный)", short = "Шлем", file = "bs_helmet.png" },
            { name = "Нимб Черного мечника (Легендарный)", short = "Нимб", file = "bs_halo.png" },
            { name = "Кошель Черного мечника (Легендарный)", short = "Кошель", file = "bs_pouch.png" },
            { name = "Пояс Черного мечника (Легендарный)", short = "Пояс", file = "bs_belt.png" },
            { name = "Обувь Черного мечника R (Легендарный)", short = "Обувь R", file = "bs_shoe_r.png" },
        }
    },
    {
        name = "Сет друида", setLabel = "Друид", tag = "ДРУИД",
        calcType = "standard_rating", ratingTiers = standardRatingTiers, defaultRating = 1001,
        perks = { "Замена всех анимаций персонажа (полный сет)", "Уникальное свечение при быстром беге (полный сет)", "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Нимб Друида (Легендарный)", short = "Нимб", file = "druid_halo.png" },
            { name = "Наплечник Друида (Легендарный)", short = "Наплечник", file = "druid_shoulder.png" },
            { name = "Наруч Друида (Легендарный)", short = "Наруч", file = "druid_bracer.png" },
            { name = "Обувь Друида L (Легендарный)", short = "Обувь L", file = "druid_shoe_l.png" },
            { name = "Посох Друида (Легендарный)", short = "Посох", file = "druid_staff.png" },
            { name = "Рюкзак Друида (Легендарный)", short = "Рюкзак", file = "druid_backpack.png" },
            { name = "Котелок Друида (Легендарный)", short = "Котелок", file = "druid_cauldron.png" },
            { name = "Шляпа Друида (Легендарный)", short = "Шляпа", file = "druid_hat.png" },
            { name = "Сумки Друида (Легендарный)", short = "Сумки", file = "druid_bags.png" },
            { name = "Колбы Друида (Легендарный)", short = "Колбы", file = "druid_flasks.png" },
            { name = "Обувь Друида R (Легендарный)", short = "Обувь R", file = "druid_shoe_r.png" },
        }
    },
    {
        name = "Сет лича", setLabel = "Лич", tag = "ЛИЧ",
        calcType = "standard_rating", ratingTiers = standardRatingTiers, defaultRating = 1001,
        perks = { "Замена всех анимаций персонажа (полный сет)", "Уникальное свечение при быстром беге (полный сет)", "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Сердце Лича (Легендарный)", short = "Сердце", file = "lich_heart.png" },
            { name = "Кинжал Лича (Легендарный)", short = "Кинжал", file = "lich_dagger.png" },
            { name = "Перчатка Лича (Легендарный)", short = "Перчатка", file = "lich_glove.png" },
            { name = "Сапоги лича L (Легендарный)", short = "Сапоги L", file = "lich_boots_l.png" },
            { name = "Сапоги лича R (Легендарный)", short = "Сапоги R", file = "lich_boots_r.png" },
            { name = "Меч Лича (Легендарный)", short = "Меч", file = "lich_sword.png" },
            { name = "Чемодан Лича (Легендарный)", short = "Чемодан", file = "lich_suitcase.png" },
            { name = "Нимб Лича (Легендарный)", short = "Нимб", file = "lich_halo.png" },
            { name = "Наплечник Лича (Легендарный)", short = "Наплечник", file = "lich_shoulder.png" },
            { name = "Бронежилет Лича (Легендарный)", short = "Бронежилет", file = "lich_vest.png" },
            { name = "Шлем Лича (Легендарный)", short = "Шлем", file = "lich_helmet.png" }
        }
    },
    {
        name = "Сет ведьмы", setLabel = "Ведьма", tag = "ВЕДЬМА",
        calcType = "standard_rating", ratingTiers = standardRatingTiers, defaultRating = 1001,
        perks = { "Замена всех анимаций персонажа (полный сет)", "Уникальное свечение при быстром беге (полный сет)", "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Бронежилет Ведьмы (Легендарный)", short = "Бронежилет", file = "witch_vest.png" },
            { name = "Метла ведьмы (Легендарный)", short = "Метла", file = "witch_broom.png" },
            { name = "Чемодан Ведьмы (Легендарный)", short = "Чемодан", file = "witch_suitcase.png" },
            { name = "Котелок Ведьмы (Легендарный)", short = "Котелок", file = "witch_cauldron.png" },
            { name = "Летающий кот Ведьмы (Легендарный)", short = "Кот", file = "witch_cat.png" },
            { name = "Палка Сейлор Мун (Легендарный)", short = "Палка", file = "witch_sailor_wand.png" },
            { name = "Ботинки ведьмы L (Легендарный)", short = "Ботинки L", file = "witch_boots_l.png" },
            { name = "Ботинки ведьмы R (Легендарный)", short = "Ботинки R", file = "witch_boots_r.png" },
            { name = "Шляпа ведьмы (Легендарный)", short = "Шляпа", file = "witch_hat.png" },
            { name = "Нимб ведьмы (Легендарный)", short = "Нимб", file = "witch_halo.png" },
            { name = "Ожерелье ведьмы (Легендарный)", short = "Ожерелье", file = "witch_necklace.png" }
        }
    },
    {
        name = "Сет медведя", setLabel = "Медведь", tag = "МЕДВЕДЬ",
        calcType = "standard_rating", ratingTiers = standardRatingTiers, defaultRating = 1001,
        perks = { "Замена всех анимаций персонажа (полный сет)", "Уникальное свечение при быстром беге (полный сет)", "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Обувь медведя L (Легендарный)", short = "Обувь L", file = "bear_shoe_l.png" },
            { name = "Броня медведя (Легендарный)", short = "Броня", file = "bear_armor.png" },
            { name = "Наплечник медведя (Легендарный)", short = "Наплечник", file = "bear_shoulder.png" },
            { name = "Шапка медведя (Легендарный)", short = "Шапка", file = "bear_hat.png" },
            { name = "Пояс медведя (Легендарный)", short = "Пояс", file = "bear_belt.png" },
            { name = "Наруч медведя (Легендарный)", short = "Наруч", file = "bear_bracer.png" },
            { name = "Нимб медведя (Легендарный)", short = "Нимб", file = "bear_halo.png" },
            { name = "Плащ медведя (Легендарный)", short = "Плащ", file = "bear_cloak.png" },
            { name = "Ожерелье медведя (Легендарный)", short = "Ожерелье", file = "bear_necklace.png" },
            { name = "Топор медведя (Легендарный)", short = "Топор", file = "bear_axe.png" },
            { name = "Обувь медведя R (Легендарный)", short = "Обувь R", file = "bear_shoe_r.png" }
        }
    },
    {
        name = "Сет фрирен", setLabel = "Фрирен", tag = "ФРИРЕН",
        calcType = "standard_rating", ratingTiers = standardRatingTiers, defaultRating = 1001,
        perks = { "Замена всех анимаций персонажа (полный сет)", "Уникальное свечение при быстром беге (полный сет)", "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Мимик Фрирен (Легендарный)", short = "Мимик", file = "frieren_mimic.png" },
            { name = "Посох Фрирен (Легендарный)", short = "Посох", file = "frieren_staff.png" },
            { name = "Нож Фрирен (Легендарный)", short = "Нож", file = "frieren_knife.png" },
            { name = "Весы Фрирен (Легендарный)", short = "Весы", file = "frieren_scales.png" },
            { name = "Обувь Фрирен L (Легендарный)", short = "Обувь L", file = "frieren_shoe_l.png" },
            { name = "Венок Фрирен (Легендарный)", short = "Венок", file = "frieren_wreath.png" },
            { name = "Ожерелье Фрирен (Легендарный)", short = "Ожерелье", file = "frieren_necklace.png" },
            { name = "Щит Фрирен (Легендарный)", short = "Щит", file = "frieren_shield.png" },
            { name = "Гримуар Фрирен (Легендарный)", short = "Гримуар", file = "frieren_grimoire.png" },
            { name = "Нимб Фрирен (Легендарный)", short = "Нимб", file = "frieren_halo.png" },
            { name = "Обувь Фрирен R (Легендарный)", short = "Обувь R", file = "frieren_shoe_r.png" }
        }
    },
    {
        name = "Сет полицейский", setLabel = "Death Match", tag = "ПД / ФБР",
        calcType = "police_rating", ratingTiers = policeRatingTiers, defaultRating = 1000,
        perks = { "Действует только в Полиции или ФБР", "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Полицейская кобура (Легендарный)", short = "Кобура", file = "police_holster.png" },
            { name = "Полицейская рация (Легендарный)", short = "Рация", file = "police_radio.png" },
            { name = "Полицейский пояс из боеприпасов (Легендарный)", short = "Пояс", file = "police_ammo_belt.png" },
            { name = "Полицейский бронежилет (Легендарный)", short = "Бронежилет", file = "police_vest.png" },
            { name = "Полицейский шлем (Легендарный)", short = "Шлем", file = "police_helmet.png" },
            { name = "Полицейский сапог L (Легендарный)", short = "Сапог L", file = "police_boot_l.png" },
            { name = "Щит полицейского (Легендарный)", short = "Щит", file = "police_shield.png" },
            { name = "Электрическая дубинка (Легендарный)", short = "Дубинка", file = "police_baton.png" },
            { name = "Полицейский нимб (Легендарный)", short = "Нимб", file = "police_halo.png" },
            { name = "Полицейские наручники (Легендарный)", short = "Наручники", file = "police_handcuffs.png" },
            { name = "Полицейский сапог R (Легендарный)", short = "Сапог R", file = "police_boot_r.png" }
        }
    },
    {
        name = "Сет армейский", setLabel = "Triple War", tag = "АРМИЯ / ТСР",
        calcType = "army_rating", ratingTiers = armyRatingTiers, defaultRating = 1000,
        perks = { "Действует только в Армии или ТСР", "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Армейские берцы L (Легендарный)", short = "Берцы L", file = "army_boots_l.png" },
            { name = "Армейский модуль связи (Легендарный)", short = "Модуль", file = "army_comm_module.png" },
            { name = "Армейский наплечник (Легендарный)", short = "Наплечник", file = "army_shoulder.png" },
            { name = "Армейский наруч (Легендарный)", short = "Наруч", file = "army_bracer.png" },
            { name = "Армейский нож (Легендарный)", short = "Нож", file = "army_knife.png" },
            { name = "Армейский пистолет (Легендарный)", short = "Пистолет", file = "army_pistol.png" },
            { name = "Армейский бронежилет (Легендарный)", short = "Бронежилет", file = "army_vest.png" },
            { name = "Армейский шлем (Легендарный)", short = "Шлем", file = "army_helmet.png" },
            { name = "Армейский пояс (Легендарный)", short = "Пояс", file = "army_belt.png" },
            { name = "Армейский нимб (Легендарный)", short = "Нимб", file = "army_halo.png" },
            { name = "Армейские берцы R (Легендарный)", short = "Берцы R", file = "army_boots_r.png" }
        }
    },
    {
        name = "Сет магический", setLabel = "Прошлой эпохи", tag = "МАГИЯ",
        calcType = "magic_rating", ratingTiers = magicRatingTiers, defaultRating = 1000,
        perks = { "Крафт, /rewards (AZ Coins), лесопилка и шанс ларца", "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Магическое ожерелье (Легендарный)", short = "Ожерелье", file = "magic_necklace.png" },
            { name = "Магический посох (Легендарный)", short = "Посох", file = "magic_staff.png" },
            { name = "Магическая обувь L (Легендарный)", short = "Обувь L", file = "magic_shoe_l.png" },
            { name = "Магическая обувь R (Легендарный)", short = "Обувь R", file = "magic_shoe_r.png" },
            { name = "Магическая шляпа (Легендарный)", short = "Шляпа", file = "magic_hat.png" },
            { name = "Магическая сумка (Легендарный)", short = "Сумка", file = "magic_bag.png" },
            { name = "Магические наплечники (Легендарный)", short = "Наплечники", file = "magic_shoulder.png" },
            { name = "Магические наручи (Легендарный)", short = "Наручи", file = "magic_bracer.png" },
            { name = "Магический нимб (Легендарный)", short = "Нимб", file = "magic_halo.png" },
            { name = "Магическая накидка (Легендарный)", short = "Накидка", file = "magic_cloak.png" },
            { name = "Магический доспех (Легендарный)", short = "Доспех", file = "magic_armor.png" }
        }
    },
    {
        name = "Сет devil", setLabel = "Devil Company", tag = "DEVIL",
        calcType = "devil_rating", ratingTiers = devilRatingTiers, defaultRating = 1000,
        perks = { "Макс. HP, зарплата в банде, кейсы Capture и Frame в PayDay", "Перенос характеристик и активных свойств" },
        parts = {
            { name = "Наплечник Devil Company (Легендарный)", short = "Наплечник", file = "devil_shoulder.png" },
            { name = "Бронежилет Devil Company (Легендарный)", short = "Бронежилет", file = "devil_vest.png" },
            { name = "Левая туфля Devil Company (Легендарный)", short = "Туфля L", file = "devil_shoe_l.png" },
            { name = "Правая туфля Devil Company (Легендарный)", short = "Туфля R", file = "devil_shoe_r.png" },
            { name = "Шляпа Devil Company (Легендарный)", short = "Шляпа", file = "devil_hat.png" },
            { name = "Кошелек Devil Company (Легендарный)", short = "Кошелек", file = "devil_wallet.png" },
            { name = "Шокер Devil Company (Легендарный)", short = "Шокер", file = "devil_taser.png" },
            { name = "Медаль Devil Company (Легендарный)", short = "Медаль", file = "devil_medal.png" },
            { name = "Дубинка Devil Company (Легендарный)", short = "Дубинка", file = "devil_baton.png" },
            { name = "Нимб Devil Company (Легендарный)", short = "Нимб", file = "devil_halo.png" },
            { name = "Смайл Devil Company (Легендарный)", short = "Смайл", file = "devil_smile.png" },
            { name = "Крылья Devil Company (Легендарный)", short = "Крылья", file = "devil_wings.png" }
        }
    },
    {
        name = "Сет панковский", setLabel = "Punk", tag = "PUNK",
        calcType = "punk", ratingTiers = standardRatingTiers, defaultRating = 1001, fullSetCount = 11,
        perPart = { hp = 3, armor = 3, anarchyCasePct = 1 },
        perks = { "Базовые статы за элемент: +3 HP, +3 броня, 1% кейс Anarchy (PayDay)", "Баллончик Punk (полный сет 11 аксов): окрас White / Black или сила 100%", "Выгорание: 4-й дн. 87.5%, 5-й 75%, 6-й 62.5%, с 7-го 50%", "Разные цвета одновременно надеть нельзя; перенос свойств" },
        parts = {
            { name = "Панковская бита", short = "Бита", file = "punk_bat.png" },
            { name = "Кепка панка", short = "Кепка", file = "punk_cap.png" },
            { name = "Клатч панка", short = "Клатч", file = "punk_clutch.png" },
            { name = "Наруч панка", short = "Наруч", file = "punk_bracer.png" },
            { name = "Панковский нимб", short = "Нимб", file = "punk_halo.png" },
            { name = "Чокер панка", short = "Чокер", file = "punk_choker.png" },
            { name = "Рюкзак панка", short = "Рюкзак", file = "punk_backpack.png" },
            { name = "Бронежилет панка", short = "Бронежилет", file = "punk_vest.png" },
            { name = "Обувь панка L", short = "Обувь L", file = "punk_shoe_l.png" },
            { name = "Обувь панка R", short = "Обувь R", file = "punk_shoe_r.png" },
            { name = "Белый панковский наплечник (Легендарный)", short = "Наплечник", file = "punk_shoulder.png" }
        }
    },
    {
        name = "Сет всадника", setLabel = "Всадник", tag = "ВСАДНИК",
        calcType = "standard_rating", ratingTiers = standardRatingTiers, defaultRating = 1001,
        perks = { "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Шляпа всадника", short = "Шляпа", file = "rider_hat.png" },
            { name = "Наручь всадника", short = "Наручь", file = "rider_bracer.png" },
            { name = "Шарф всадника", short = "Шарф", file = "rider_scarf.png" },
            { name = "Наплечники всадника", short = "Наплечники", file = "rider_shoulders.png" },
            { name = "Плащ всадника", short = "Плащ", file = "rider_cloak.png" },
            { name = "Ремень всадника", short = "Ремень", file = "rider_belt.png" },
            { name = "Бронежилет всадника", short = "Бронежилет", file = "rider_vest.png" },
            { name = "Револьер всадника", short = "Револьер", file = "rider_revolver.png" },
            { name = "Сапоги всадника L", short = "Сапоги L", file = "rider_boots_l.png" },
            { name = "Сапоги всадника R", short = "Сапоги R", file = "rider_boots_r.png" },
            { name = "Нимб всадника", short = "Нимб", file = "rider_halo.png" }
        }
    },
    {
        name = "Масонский сет", setLabel = "Масон", tag = "МАСОН",
        calcType = "standard_rating", ratingTiers = standardRatingTiers, defaultRating = 1001,
        perks = { "Лимитированный коллекционный сет", "Перенос характеристик и активных свойств", "Отсутствие износа" },
        parts = {
            { name = "Масонский левый ботинок", short = "Ботинок L", file = "mason_boot_l.png" },
            { name = "Масонская маска", short = "Маска", file = "mason_mask.png" },
            { name = "Масонский меч", short = "Меч", file = "mason_sword.png" },
            { name = "Масонский правый наплечник", short = "Наплечник R", file = "mason_shoulder_r.png" },
            { name = "Масонский левый наплечник", short = "Наплечник L", file = "mason_shoulder_l.png" },
            { name = "Масонский рюкзак", short = "Рюкзак", file = "mason_backpack.png" },
            { name = "Масонский пояс", short = "Пояс", file = "mason_belt.png" },
            { name = "Масонский бронежилет", short = "Бронежилет", file = "mason_vest.png" },
            { name = "Масонский правый ботинок", short = "Ботинок R", file = "mason_boot_r.png" },
            { name = "Масонский нимб", short = "Нимб", file = "mason_halo.png" },
            { name = "Масонская цепь", short = "Цепь", file = "mason_chain.png" }
        }
    }
}

local COL_CYAN        = imgui.ImVec4(0.000, 0.900, 1.000, 1.00)
local COL_CYAN_SOFT   = imgui.ImVec4(0.000, 0.900, 1.000, 0.16)
local COL_MAGENTA     = imgui.ImVec4(1.000, 0.200, 0.560, 1.00)
local COL_MAGENTA_S   = imgui.ImVec4(1.000, 0.200, 0.560, 0.18)
local COL_MINT        = imgui.ImVec4(0.120, 0.960, 0.640, 1.00)
local COL_VIOLET      = imgui.ImVec4(0.620, 0.420, 1.000, 1.00)
local COL_RED         = imgui.ImVec4(1.000, 0.300, 0.380, 1.00)

local COL_BG_APP      = imgui.ImVec4(0.024, 0.028, 0.042, 0.99)
local COL_BG_PANEL    = imgui.ImVec4(0.052, 0.059, 0.086, 0.96)
local COL_BG_TILE     = imgui.ImVec4(0.082, 0.094, 0.136, 0.95)
local COL_BG_TILE_H   = imgui.ImVec4(0.122, 0.140, 0.198, 1.00)
local COL_BG_WELL     = imgui.ImVec4(0.016, 0.020, 0.032, 1.00)

local COL_TXT_HI      = imgui.ImVec4(0.970, 0.980, 1.000, 1.00)
local COL_TXT_MID     = imgui.ImVec4(0.580, 0.625, 0.720, 1.00)
local COL_TXT_LO      = imgui.ImVec4(0.330, 0.365, 0.440, 1.00)

local function readFileBytes(path)
    if not path or not doesFileExist(path) then return nil end
    local f = io.open(path, "rb")
    if not f then return nil end
    local data = f:read("*a")
    f:close()
    return data
end

local function isValidScriptPayload(data)
    if type(data) ~= "string" or #data < 100 then return false end
    local trimmed = data:match("^%s*(.-)%s*$") or ""
    if trimmed:sub(1, 1) == "<" then return false end
    -- Заголовок скомпилированного байткода LuaJIT начинается с ESC 'L' 'J'
    if data:sub(1, 3) == "\x1B\x4C\x4A" then
        return true
    end
    -- Исходный Lua-текст проверяем через loadstring
    return loadstring(data) ~= nil
end

local function checkAutoUpdate(silentIfUpToDate)
    if isCheckingUpdate then return end
    if not REMOTE_SCRIPT_URL or REMOTE_SCRIPT_URL == "" then
        autoUpdateStatus = "Нет URL"
        return
    end

    isCheckingUpdate = true
    autoUpdateStatus = "Проверка..."

    lua_thread.create(function()
        local tmpDir = (os.getenv("TEMP") or (getWorkingDirectory() .. "\\config")) .. "\\"
        local tmpFile = tmpDir .. "csets_auto_update.bin"
        if doesFileExist(tmpFile) then pcall(os.remove, tmpFile) end

        local okDl = pcall(downloadUrlToFile, REMOTE_SCRIPT_URL, tmpFile)
        local remoteBytes = nil

        if okDl then
            for _ = 1, 60 do
                wait(100)
                local content = readFileBytes(tmpFile)
                if content and #content > 100 then
                    local trimmed = content:match("^%s*(.-)%s*$") or ""
                    if trimmed:sub(1, 1) ~= "<" then
                        remoteBytes = content
                        break
                    end
                end
            end
        end

        if doesFileExist(tmpFile) then pcall(os.remove, tmpFile) end

        if not remoteBytes or not isValidScriptPayload(remoteBytes) then
            autoUpdateStatus = "Ошибка сети/файла"
            isCheckingUpdate = false
            if not silentIfUpToDate then
                sampAddChatMessage("{FF4D61}[CYBER HUD] {FFFFFF}Не удалось получить корректное обновление.", -1)
            end
            return
        end

        local localBytes = readFileBytes(thisScript().path)
        if localBytes and remoteBytes == localBytes then
            autoUpdateStatus = "Актуально (v" .. SCRIPT_VERSION .. ")"
            isCheckingUpdate = false
            if not silentIfUpToDate then
                sampAddChatMessage("{1EF4A3}[CYBER HUD] {FFFFFF}Установлена последняя версия скрипта.", -1)
            end
            return
        end

        autoUpdateStatus = "Обновление..."
        sampAddChatMessage("{00E6FF}[CYBER HUD] {FFFFFF}Найдено обновление скрипта. Применяю...", -1)

        if renderWindow then renderWindow[0] = false end
        wait(150)

        local fOut = io.open(thisScript().path, "wb")
        if not fOut then
            autoUpdateStatus = "Нет доступа к файлу"
            isCheckingUpdate = false
            return
        end
        fOut:write(remoteBytes)
        fOut:close()

        autoUpdateStatus = "Перезапуск..."
        sampAddChatMessage("{1EF4A3}[CYBER HUD] {FFFFFF}Скрипт обновлён! Перезагрузка...", -1)
        wait(250)

        isCheckingUpdate = false
        thisScript():reload()
    end)
end

local function getImGuiTableFlags()
    local tf = imgui.TableFlags or imgui.ImGuiTableFlags
    if type(tf) == "table" then
        local f = (tf.ScrollX or 0)
            + (tf.ScrollY or 0)
            + (tf.RowBg or 0)
            + (tf.BordersInnerV or 0)
            + (tf.BordersOuter or 0)
            + (tf.Resizable or 0)
        return f
    end
    return 0
end

local function ensureTempIconsDir()
    if not doesDirectoryExist(tempIconsDir) then
        createDirectory(tempIconsDir)
    end
end

local function buildIconUrl(filename)
    local cleanFile = tostring(filename or "")
    local cleanSub = tostring(ICONS_SUBDIR or "")
    if cleanSub ~= "" and string.sub(cleanSub, -1) ~= "/" then
        cleanSub = cleanSub .. "/"
    end
    return ICONS_CDN_BASE .. cleanSub .. cleanFile
end

local function cleanupTempIconFile(filePath)
    if filePath and doesFileExist(filePath) then
        pcall(os.remove, filePath)
    end
end

local function loadRemoteTextureAsync(setIdx, partIdx, filename)
    if not filename or filename == "" then return end

    texLoading[setIdx] = texLoading[setIdx] or {}
    texFailed[setIdx] = texFailed[setIdx] or {}
    partTextures[setIdx] = partTextures[setIdx] or {}

    if partTextures[setIdx][partIdx] ~= nil or texLoading[setIdx][partIdx] then
        return
    end

    texLoading[setIdx][partIdx] = true
    texFailed[setIdx][partIdx] = false

    local url = buildIconUrl(filename)
    local tmpFile = tempIconsDir .. string.format("s%d_p%d_%s", setIdx, partIdx, filename)

    lua_thread.create(function()
        ensureTempIconsDir()
        cleanupTempIconFile(tmpFile)

        local downloaded = false
        for attempt = 1, 3 do
            cleanupTempIconFile(tmpFile)
            wait(100)

            local okDl = pcall(downloadUrlToFile, url, tmpFile)
            if okDl then
                for _ = 1, 40 do
                    wait(100)
                    if doesFileExist(tmpFile) then
                        local f = io.open(tmpFile, "rb")
                        if f then
                            local size = f:seek("end")
                            f:close()
                            if size and size > 0 then
                                downloaded = true
                                break
                            end
                        end
                    end
                end
            end

            if downloaded then break end
            wait(300 * attempt)
        end

        if downloaded and doesFileExist(tmpFile) then
            local okTex, tex = pcall(imgui.CreateTextureFromFile, tmpFile)
            cleanupTempIconFile(tmpFile)

            if okTex and tex then
                partTextures[setIdx][partIdx] = tex
                texFailed[setIdx][partIdx] = false
            else
                texFailed[setIdx][partIdx] = true
            end
        else
            cleanupTempIconFile(tmpFile)
            texFailed[setIdx][partIdx] = true
        end

        texLoading[setIdx][partIdx] = false
    end)
end

local function drawPartIcon(setIdx, partIdx, sizeX, sizeY, noImgLabel)
    local tex = partTextures[setIdx] and partTextures[setIdx][partIdx]
    if tex then
        imgui.Image(tex, imgui.ImVec2(sizeX, sizeY))
        return true
    end

    local part = collectionSets[setIdx] and collectionSets[setIdx].parts and collectionSets[setIdx].parts[partIdx]
    if part and part.file and not (texFailed[setIdx] and texFailed[setIdx][partIdx]) then
        loadRemoteTextureAsync(setIdx, partIdx, part.file)
    end

    if noImgLabel and noImgLabel ~= "" then
        imgui.BeginChild("##no_icon_" .. tostring(setIdx) .. "_" .. tostring(partIdx), imgui.ImVec2(sizeX, sizeY), true, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
            imgui.Spacing()
            imgui.Spacing()
            imgui.TextColored(COL_TXT_LO, u8(noImgLabel))
        imgui.EndChild()
    else
        imgui.TextColored(COL_TXT_LO, u8"—")
    end
    return false
end

local function loadAllTextures()
    ensureTempIconsDir()
    for sIdx, set in ipairs(collectionSets) do
        partTextures[sIdx] = {}
        texLoading[sIdx] = {}
        texFailed[sIdx] = {}
        for pIdx, part in ipairs(set.parts) do
            loadRemoteTextureAsync(sIdx, pIdx, part.file)
        end
    end
end

local function formatNum(val)
    if type(val) ~= "number" then return "0" end
    local rounded = math.floor(val * 100 + 0.5) / 100
    local intPart = math.floor(rounded)
    local fracPart = math.floor((rounded - intPart) * 100 + 0.5)
    if fracPart == 0 then
        return tostring(intPart)
    elseif fracPart % 10 == 0 then
        return tostring(intPart) .. "." .. tostring(math.floor(fracPart / 10))
    else
        return tostring(intPart) .. "." .. string.format("%02d", fracPart)
    end
end

local function formatMoney(val)
    local n = math.floor((tonumber(val) or 0) + 0.5)
    local neg = ""
    if n < 0 then
        neg = "-"
        n = math.abs(n)
    end
    local s = tostring(n)
    local formatted = s
    while true do
        local k
        formatted, k = string.gsub(formatted, "^(%d+)(%d%d%d)", "%1.%2")
        if k == 0 then break end
    end
    return neg .. formatted .. "$"
end

local function getPunkWearFactor(days)
    if days <= 3 then return 1.000
    elseif days == 4 then return 0.875
    elseif days == 5 then return 0.750
    elseif days == 6 then return 0.625
    else return 0.500
    end
end

local function resolveRatingTier(tiers, rating)
    if not tiers or #tiers == 0 then return nil end
    local matched = tiers[1]
    for _, tier in ipairs(tiers) do
        if rating >= tier.min then
            matched = tier
        end
    end
    return matched
end

local function getSetRatingColumns(setData)
    local cols = {}
    if setData and setData.ratingTiers and #setData.ratingTiers > 0 then
        for _, t in ipairs(setData.ratingTiers) do
            table.insert(cols, {
                rating = tonumber(t.min) or 1000,
                label = t.label or tostring(t.min)
            })
        end
    else
        local defR = (setData and setData.defaultRating) or 1000
        table.insert(cols, { rating = defR, label = tostring(defR) })
    end
    return cols
end

local function getPriceForExactRating(setIdx, partIdx, ratingKey)
    local rNum = tonumber(ratingKey) or 0
    if remoteRatingPrices[setIdx] and remoteRatingPrices[setIdx][partIdx] then
        local remoteVal = remoteRatingPrices[setIdx][partIdx][rNum]
        if remoteVal ~= nil and tonumber(remoteVal) > 0 then
            return math.floor(tonumber(remoteVal))
        end
    end
    return 0
end

local function addCollectionPriceItem(setIdx, partIdx, ratingLabel, unitPrice)
    local price = math.floor(tonumber(unitPrice) or 0)
    if price <= 0 then return end
    local setData = collectionSets[setIdx]
    local partData = setData and setData.parts[partIdx]
    if not partData then return end

    tableSelectedPartIndex = partIdx
    local key = tostring(setIdx) .. ":" .. tostring(partIdx) .. ":" .. tostring(ratingLabel)
    for _, item in ipairs(tableCollectionItems) do
        if item.key == key then
            item.qty = (item.qty or 1) + 1
            item.unitPrice = price
            return
        end
    end

    table.insert(tableCollectionItems, {
        key = key,
        setIdx = setIdx,
        partIdx = partIdx,
        setLabel = tostring(setData.setLabel or setData.name),
        partName = tostring(partData.short or partData.name),
        ratingLabel = tostring(ratingLabel),
        unitPrice = price,
        qty = 1
    })
end

local function getTableCollectionSummary()
    local totalSum = 0
    local totalCount = 0
    for _, item in ipairs(tableCollectionItems) do
        local q = math.max(1, math.floor(tonumber(item.qty) or 1))
        local p = math.floor(tonumber(item.unitPrice) or 0)
        totalSum = totalSum + (p * q)
        totalCount = totalCount + q
    end
    return math.floor(totalSum), totalCount
end

local function getDevilExtraSalaryPct()
    local sum = 0
    if devilGangChainEnabled[0] then sum = sum + 17 end
    if devilVeteranCertEnabled[0] then sum = sum + 11 end
    if devilHotelEnabled[0] then sum = sum + 10 end
    if devilSpaceHouseEnabled[0] then sum = sum + 10 end

    local gIdx = devilGuardIndex[0] + 1
    local gOpt = devilGuardOptions[gIdx]
    if gOpt and gOpt.pct then
        sum = sum + gOpt.pct
    end
    return sum
end

local function saveSettingsToIni()
    if not iniData.settings then iniData.settings = {} end
    iniData.settings.devil_salary = devilSalaryInput[0]
    iniData.settings.devil_mult = devilTicketMult[0]
    iniData.settings.devil_hours = devilHoursPerDay[0]
    iniData.settings.devil_chain = devilGangChainEnabled[0] and 1 or 0
    iniData.settings.devil_vet = devilVeteranCertEnabled[0] and 1 or 0
    iniData.settings.devil_hotel = devilHotelEnabled[0] and 1 or 0
    iniData.settings.devil_space = devilSpaceHouseEnabled[0] and 1 or 0
    iniData.settings.devil_guard_idx = devilGuardIndex[0]
    iniData.settings.sm_enabled = shadowMoonEnabled[0] and 1 or 0
    for i = 1, 6 do
        iniData.settings["sm_c" .. i] = shadowMoonColorMatch[i][0] and 1 or 0
    end
    inicfg.save(iniData, iniFileName)
end

local function computeShadowMoonBonus()
    local matchedCount = 0
    local sumDef, sumRegen, sumDmg, sumCrit, sumHp, sumArmor, sumStun, sumAntiStun = 0, 0, 0, 0, 0, 0, 0, 0
    local sumGangPct, sumCodePct, sumPaydayMat, sumPaydayDiv = 0, 0, 0, 0

    for i = 1, 6 do
        if shadowMoonColorMatch[i][0] then
            matchedCount = matchedCount + 1
            local c = shadowMoonColorParts[i]
            sumDef = sumDef + c.def
            sumRegen = sumRegen + c.regen
            sumDmg = sumDmg + c.dmg
            sumCrit = sumCrit + c.crit
            sumHp = sumHp + c.hp
            sumArmor = sumArmor + c.armor
            sumStun = sumStun + c.stun
            sumAntiStun = sumAntiStun + c.antiStun
            sumGangPct = sumGangPct + c.gangSalaryPct
            sumCodePct = sumCodePct + c.codeRewardPct
            sumPaydayMat = sumPaydayMat + c.paydayMat
            sumPaydayDiv = sumPaydayDiv + c.paydayDiv
        end
    end

    local loyaltyLevel = 1 + matchedCount
    local active = shadowMoonEnabled[0]

    return {
        active = active,
        matchedCount = matchedCount,
        loyaltyLevel = loyaltyLevel,
        loyaltyText = string.format("%d/7", loyaltyLevel),
        def = active and sumDef or 0,
        regen = active and sumRegen or 0,
        dmg = active and sumDmg or 0,
        crit = active and sumCrit or 0,
        hp = active and sumHp or 0,
        armor = active and sumArmor or 0,
        stun = active and sumStun or 0,
        antiStun = active and sumAntiStun or 0,
        gangSalaryPct = active and sumGangPct or 0,
        codeRewardPct = active and sumCodePct or 0,
        paydayMat = active and sumPaydayMat or 0,
        paydayDiv = active and sumPaydayDiv or 0
    }
end

local function savePartStateToIni(setIdx, partIdx)
    if not iniData.parts then iniData.parts = {} end
    local rVal = partRatings[setIdx] and partRatings[setIdx][partIdx] or 1000
    local eVal = (partEnabled[setIdx] and partEnabled[setIdx][partIdx]) and 1 or 0
    iniData.parts["r_" .. setIdx .. "_" .. partIdx] = rVal
    iniData.parts["e_" .. setIdx .. "_" .. partIdx] = eVal
    inicfg.save(iniData, iniFileName)
end

local function syncPartBuffer(setIdx, partIdx)
    local rVal = partRatings[setIdx][partIdx]
    if not partRatingBuffers[setIdx] then partRatingBuffers[setIdx] = {} end
    if not partRatingBuffers[setIdx][partIdx] then
        partRatingBuffers[setIdx][partIdx] = imgui.new.int(rVal)
    else
        partRatingBuffers[setIdx][partIdx][0] = rVal
    end
end

local function resetPriceTables()
    for sIdx, set in ipairs(collectionSets) do
        remoteRatingPrices[sIdx] = {}
        for pIdx = 1, #set.parts do
            remoteRatingPrices[sIdx][pIdx] = {}
        end
    end
end

local function parsePriceJson(raw)
    if type(raw) ~= "string" or raw == "" then return nil end
    local trimmed = string.match(raw, "^%s*(.-)%s*$") or raw
    if string.sub(trimmed, 1, 1) == "<" then return nil end

    local map = {}
    for k, v in string.gmatch(raw, '"(%d+_%d+[_:]%d+)"%s*:%s*"?([%d%s_%.]+)"?') do
        local cleanNum = string.gsub(tostring(v or "0"), "[^%d]", "")
        if cleanNum ~= "" then
            map[k] = tonumber(cleanNum) or 0
        end
    end
    return next(map) and map or nil
end

local function applyPriceMap(map)
    resetPriceTables()
    if type(map) ~= "table" then return end
    for sIdx, set in ipairs(collectionSets) do
        for pIdx = 1, #set.parts do
            local baseKey = tostring(sIdx) .. "_" .. tostring(pIdx)
            local cols = getSetRatingColumns(set)
            for _, col in ipairs(cols) do
                local rKey1 = baseKey .. "_" .. tostring(col.rating)
                local rKey2 = baseKey .. ":" .. tostring(col.rating)
                local rVal = map[rKey1] or map[rKey2]
                if rVal ~= nil then
                    remoteRatingPrices[sIdx][pIdx][col.rating] = math.max(0, math.floor(tonumber(rVal) or 0))
                end
            end
        end
    end
end

local function loadCachedPrices()
    if not doesFileExist(pricesCachePath) then return false end
    local f = io.open(pricesCachePath, "r")
    if not f then return false end
    local content = f:read("*a")
    f:close()
    local map = parsePriceJson(content)
    if map then
        applyPriceMap(map)
        priceSyncStatus = "Кэш"
        return true
    end
    return false
end

local function tryParseAndSavePricesFile(path)
    if not doesFileExist(path) then return false end
    local f = io.open(path, "r")
    if not f then return false end
    local txt = f:read("*a")
    f:close()
    if not txt or #txt < 4 then return false end

    local map = parsePriceJson(txt)
    if not map then return false end

    applyPriceMap(map)
    local fOut = io.open(pricesCachePath, "w")
    if fOut then
        fOut:write(txt)
        fOut:close()
    end
    return true
end

local function syncPricesNow()
    if isSyncingPrices then return end
    if not PRICES_URL or PRICES_URL == "" then
        priceSyncStatus = "Нет URL"
        return
    end

    isSyncingPrices = true
    priceSyncStatus = "Обновление..."

    lua_thread.create(function()
        for attempt = 1, 3 do
            if doesFileExist(pricesTempPath) then
                pcall(os.remove, pricesTempPath)
            end
            wait(150)

            local okDl = pcall(downloadUrlToFile, PRICES_URL, pricesTempPath)
            if okDl then
                for _ = 1, 50 do
                    wait(100)
                    if doesFileExist(pricesTempPath) then
                        local fCheck = io.open(pricesTempPath, "r")
                        if fCheck then
                            local raw = fCheck:read("*a")
                            fCheck:close()
                            if raw and #raw > 10 and string.sub(string.match(raw, "^%s*(.-)%s*$") or "", 1, 1) ~= "<" then
                                if tryParseAndSavePricesFile(pricesTempPath) then
                                    pcall(os.remove, pricesTempPath)
                                    priceSyncStatus = "Актуально"
                                    isSyncingPrices = false
                                    return
                                end
                            end
                        end
                    end
                end
            end

            if doesFileExist(pricesTempPath) then
                pcall(os.remove, pricesTempPath)
            end
            wait(400 * attempt)
        end

        isSyncingPrices = false
        if loadCachedPrices() then
            priceSyncStatus = "Кэш"
        else
            priceSyncStatus = "Ошибка сети"
        end
    end)
end

local function initPartsState()
    if not iniData.parts then iniData.parts = {} end
    if not iniData.settings then iniData.settings = {} end

    local savedSal = tonumber(iniData.settings.devil_salary)
    if savedSal and savedSal >= 0 then devilSalaryInput[0] = math.floor(savedSal) end

    local savedMult = tonumber(iniData.settings.devil_mult)
    if savedMult == 1 or savedMult == 3 or savedMult == 4 then devilTicketMult[0] = math.floor(savedMult) end

    local savedHours = tonumber(iniData.settings.devil_hours)
    if savedHours and savedHours >= 1 and savedHours <= 24 then devilHoursPerDay[0] = math.floor(savedHours) end

    if iniData.settings.devil_chain ~= nil then devilGangChainEnabled[0] = (tonumber(iniData.settings.devil_chain) ~= 0) end
    if iniData.settings.devil_vet ~= nil then devilVeteranCertEnabled[0] = (tonumber(iniData.settings.devil_vet) ~= 0) end
    if iniData.settings.devil_hotel ~= nil then devilHotelEnabled[0] = (tonumber(iniData.settings.devil_hotel) ~= 0) end
    if iniData.settings.devil_space ~= nil then devilSpaceHouseEnabled[0] = (tonumber(iniData.settings.devil_space) ~= 0) end

    local savedGuardIdx = tonumber(iniData.settings.devil_guard_idx)
    if savedGuardIdx and savedGuardIdx >= 0 and savedGuardIdx < #devilGuardOptions then
        devilGuardIndex[0] = math.floor(savedGuardIdx)
    end

    local savedSmEn = tonumber(iniData.settings.sm_enabled)
    if savedSmEn ~= nil then shadowMoonEnabled[0] = (tonumber(savedSmEn) ~= 0) end

    for i = 1, 6 do
        local cVal = tonumber(iniData.settings["sm_c" .. i])
        if cVal ~= nil then shadowMoonColorMatch[i][0] = (cVal ~= 0) end
    end

    resetPriceTables()

    for sIdx, set in ipairs(collectionSets) do
        partRatings[sIdx] = {}
        partEnabled[sIdx] = {}
        partRatingBuffers[sIdx] = {}
        local defR = set.defaultRating or 1000

        for pIdx = 1, #set.parts do
            local savedR = tonumber(iniData.parts["r_" .. sIdx .. "_" .. pIdx])
            local savedE = tonumber(iniData.parts["e_" .. sIdx .. "_" .. pIdx])

            local rVal = (savedR ~= nil and savedR >= 0) and math.floor(savedR) or defR
            local eVal = (savedE ~= nil) and (savedE ~= 0) or true

            partRatings[sIdx][pIdx] = rVal
            partEnabled[sIdx][pIdx] = eVal
            partRatingBuffers[sIdx][pIdx] = imgui.new.int(rVal)
        end
    end

    loadCachedPrices()
end

local function setPartRatingValue(setIdx, partIdx, newRating)
    if newRating < 0 then newRating = 0 end
    partRatings[setIdx][partIdx] = newRating
    syncPartBuffer(setIdx, partIdx)
    savePartStateToIni(setIdx, partIdx)
end

local function setPartEnabledValue(setIdx, partIdx, enabled)
    partEnabled[setIdx][partIdx] = enabled
    savePartStateToIni(setIdx, partIdx)
end

local function applyRatingToAllParts(setIdx, newRating)
    if newRating < 0 then newRating = 0 end
    local set = collectionSets[setIdx]
    if not set then return end
    for pIdx = 1, #set.parts do
        partRatings[setIdx][pIdx] = newRating
        syncPartBuffer(setIdx, pIdx)
        savePartStateToIni(setIdx, pIdx)
    end
end

local function setAllPartsEnabled(setIdx, enabled)
    local set = collectionSets[setIdx]
    if not set then return end
    for pIdx = 1, #set.parts do
        partEnabled[setIdx][pIdx] = enabled
        savePartStateToIni(setIdx, pIdx)
    end
end

local function computeAssembledStats(setIdx, setData)
    local enabledCount = 0
    local totalParts = #setData.parts

    local sumHp, sumArmor, sumCd = 0, 0, 0
    local sumSalary, sumArrest, sumDelivery, sumWork, sumDeposit = 0, 0, 0, 0, 0
    local sumCraft, sumRewards, sumWood, sumCrate = 0, 0, 0, 0
    local sumGang, sumCapture, sumFrame, sumAnarchy = 0, 0, 0, 0

    for pIdx = 1, totalParts do
        if partEnabled[setIdx] and partEnabled[setIdx][pIdx] then
            enabledCount = enabledCount + 1
            local r = partRatings[setIdx][pIdx] or (setData.defaultRating or 1000)
            local tier = setData.ratingTiers and resolveRatingTier(setData.ratingTiers, r) or nil

            if setData.calcType == "standard_rating" and tier then
                sumHp = sumHp + tier.hp
                sumArmor = sumArmor + tier.armor
                sumCd = sumCd + tier.cdPct
            elseif setData.calcType == "police_rating" and tier then
                sumSalary = sumSalary + tier.salaryPct
                sumArrest = sumArrest + tier.arrestPct
                sumWork = sumWork + tier.workPct
                sumDeposit = sumDeposit + tier.depositPct
            elseif setData.calcType == "army_rating" and tier then
                sumSalary = sumSalary + tier.salaryPct
                sumDelivery = sumDelivery + tier.deliveryPct
                sumWork = sumWork + tier.workPct
                sumDeposit = sumDeposit + tier.depositPct
            elseif setData.calcType == "magic_rating" and tier then
                sumCraft = sumCraft + tier.craftPct
                sumRewards = sumRewards + tier.rewardsPct
                sumWood = sumWood + tier.woodPct
                sumCrate = sumCrate + tier.cratePct
            elseif setData.calcType == "devil_rating" and tier then
                sumHp = sumHp + tier.hp
                sumGang = sumGang + tier.gangPct
                sumCapture = sumCapture + tier.capturePct
                sumFrame = sumFrame + tier.framePct
            elseif setData.calcType == "punk" then
                local p = setData.perPart
                sumHp = sumHp + p.hp + (tier and tier.hp or 0)
                sumArmor = sumArmor + p.armor + (tier and tier.armor or 0)
                sumCd = sumCd + (tier and tier.cdPct or 0)
                sumAnarchy = sumAnarchy + p.anarchyCasePct
            end
        end
    end

    local sm = (setData.calcType == "devil_rating") and computeShadowMoonBonus() or nil
    local extraPct = (setData.calcType == "devil_rating") and getDevilExtraSalaryPct() or 0
    local baseSal = math.max(0, devilSalaryInput[0])
    local mult = devilTicketMult[0]
    if mult ~= 1 and mult ~= 3 and mult ~= 4 then mult = 1 end

    local totalGangPct = sumGang + (sm and sm.gangSalaryPct or 0) + extraPct
    local paydaySalary = baseSal * (1 + totalGangPct / 100) * mult
    local hourlySalary = paydaySalary * 2
    local hoursPerDay = math.max(1, math.min(24, devilHoursPerDay[0]))
    local dailySalary = hourlySalary * hoursPerDay
    local weeklySalary = dailySalary * 7

    return {
        enabledCount = enabledCount,
        totalParts = totalParts,
        hp = sumHp,
        armor = sumArmor,
        cd = sumCd,
        salary = sumSalary,
        arrest = sumArrest,
        delivery = sumDelivery,
        work = sumWork,
        deposit = sumDeposit,
        craft = sumCraft,
        rewards = sumRewards,
        wood = sumWood,
        crate = sumCrate,
        gang = sumGang,
        extraPct = extraPct,
        totalGangPct = totalGangPct,
        ticketMult = mult,
        baseSalaryMoney = baseSal,
        paydaySalary = paydaySalary,
        hourlySalary = hourlySalary,
        dailySalary = dailySalary,
        weeklySalary = weeklySalary,
        hoursPerDay = hoursPerDay,
        paydayMat = sm and sm.paydayMat or 0,
        paydayDiv = sm and sm.paydayDiv or 0,
        capture = sumCapture,
        frame = sumFrame,
        anarchy = sumAnarchy,
        sm = sm
    }
end

local function applyTheme()
    local style = imgui.GetStyle()
    local colors = style.Colors

    style.WindowRounding = 16.0
    style.ChildRounding = 12.0
    style.FrameRounding = 8.0
    style.PopupRounding = 10.0
    style.ScrollbarRounding = 10.0
    style.GrabRounding = 8.0
    style.WindowBorderSize = 1.0
    style.ChildBorderSize = 1.0
    style.FrameBorderSize = 1.0
    style.WindowPadding = imgui.ImVec2(14, 14)
    style.FramePadding = imgui.ImVec2(10, 6)
    style.ItemSpacing = imgui.ImVec2(8, 7)
    style.ItemInnerSpacing = imgui.ImVec2(6, 5)
    style.ScrollbarSize = 7.0

    local hairLine = imgui.ImVec4(0.180, 0.220, 0.320, 0.34)

    colors[imgui.Col.WindowBg]           = COL_BG_APP
    colors[imgui.Col.ChildBg]            = COL_BG_PANEL
    colors[imgui.Col.PopupBg]            = COL_BG_TILE
    colors[imgui.Col.Border]             = hairLine
    colors[imgui.Col.TitleBg]            = imgui.ImVec4(0.020, 0.024, 0.036, 1.00)
    colors[imgui.Col.TitleBgActive]      = imgui.ImVec4(0.032, 0.038, 0.056, 1.00)
    colors[imgui.Col.FrameBg]            = COL_BG_TILE
    colors[imgui.Col.FrameBgHovered]     = COL_BG_TILE_H
    colors[imgui.Col.FrameBgActive]      = COL_CYAN_SOFT
    colors[imgui.Col.Button]             = COL_BG_TILE
    colors[imgui.Col.ButtonHovered]      = COL_BG_TILE_H
    colors[imgui.Col.ButtonActive]       = COL_CYAN_SOFT
    colors[imgui.Col.Header]             = COL_CYAN_SOFT
    colors[imgui.Col.HeaderHovered]      = imgui.ImVec4(0.000, 0.900, 1.000, 0.22)
    colors[imgui.Col.HeaderActive]       = imgui.ImVec4(0.000, 0.900, 1.000, 0.32)
    colors[imgui.Col.CheckMark]          = COL_CYAN
    colors[imgui.Col.SliderGrab]         = COL_CYAN
    colors[imgui.Col.SliderGrabActive]   = COL_MINT
    colors[imgui.Col.Separator]          = hairLine
    colors[imgui.Col.ScrollbarBg]        = COL_BG_WELL
    colors[imgui.Col.ScrollbarGrab]      = imgui.ImVec4(0.000, 0.900, 1.000, 0.35)
    colors[imgui.Col.ScrollbarGrabHovered] = COL_CYAN
end

local function drawTopDualGlowBar()
    local dl = imgui.GetWindowDrawList()
    local wp = imgui.GetWindowPos()
    local ws = imgui.GetWindowSize()
    local midX = wp.x + ws.x * 0.5
    local c1 = imgui.ColorConvertFloat4ToU32(COL_CYAN)
    local c2 = imgui.ColorConvertFloat4ToU32(COL_MAGENTA)
    local g1 = imgui.ColorConvertFloat4ToU32(imgui.ImVec4(0.0, 0.9, 1.0, 0.12))
    local g2 = imgui.ColorConvertFloat4ToU32(imgui.ImVec4(1.0, 0.2, 0.56, 0.12))

    dl:AddRectFilled(imgui.ImVec2(wp.x + 2, wp.y), imgui.ImVec2(midX, wp.y + 2), c1, 2.0)
    dl:AddRectFilled(imgui.ImVec2(midX, wp.y), imgui.ImVec2(wp.x + ws.x - 2, wp.y + 2), c2, 2.0)
    dl:AddRectFilled(imgui.ImVec2(wp.x + 2, wp.y + 2), imgui.ImVec2(midX, wp.y + 7), g1, 0.0)
    dl:AddRectFilled(imgui.ImVec2(midX, wp.y + 2), imgui.ImVec2(wp.x + ws.x - 2, wp.y + 7), g2, 0.0)
end

local function renderSyncStatusPill()
    local col = COL_TXT_MID
    if priceSyncStatus == "Актуально" then
        col = COL_MINT
    elseif string.find(priceSyncStatus, "Ошибка", 1, true) then
        col = COL_RED
    elseif priceSyncStatus == "Обновление..." then
        col = COL_CYAN
    elseif priceSyncStatus == "Кэш" then
        col = COL_VIOLET
    end

    local dl = imgui.GetWindowDrawList()
    local p = imgui.GetCursorScreenPos()
    dl:AddCircleFilled(imgui.ImVec2(p.x + 5, p.y + 8), 3.5, imgui.ColorConvertFloat4ToU32(col))
    imgui.SetCursorPosX(imgui.GetCursorPosX() + 14)
    imgui.TextColored(col, u8(priceSyncStatus))
end

local function renderPriceTabCollectionBlock(totalW, blockH)
    local curSet = collectionSets[tableSetIndex]
    local totalSum, totalCount = getTableCollectionSummary()

    imgui.BeginChild("##qt_collection_slot_block", imgui.ImVec2(totalW, blockH), true)
        imgui.TextColored(COL_CYAN, u8"СБОР ПО ЦЕНАМ")
        imgui.SameLine()
        imgui.TextColored(COL_MAGENTA, u8(string.format("[%d]", totalCount)))

        imgui.TextColored(COL_TXT_MID, u8"Сумма:")
        imgui.SameLine()
        imgui.TextColored(COL_MINT, u8(formatMoney(totalSum)))

        if #tableCollectionItems > 0 then
            imgui.SameLine()
            if imgui.SmallButton(u8"Очистить##qt_col_clear") then
                tableCollectionItems = {}
            end
        end

        imgui.Spacing()
        imgui.Separator()
        imgui.Spacing()

        if #tableCollectionItems == 0 then
            imgui.TextWrapped(u8"Кликай по ценам слева — элементы появятся здесь с подсчётом суммы.")
        else
            local cols = 3
            local availW = imgui.GetContentRegionAvail().x
            local spX = imgui.GetStyle().ItemSpacing.x
            local cardW = math.floor((availW - spX * (cols - 1)) / cols)
            if cardW < 84 then cardW = 84 end
            local cardH = 98
            local shown = 0
            local removeIdx = nil

            for idx, item in ipairs(tableCollectionItems) do
                if shown > 0 and (shown % cols) ~= 0 then imgui.SameLine() end

                local q = math.max(1, math.floor(tonumber(item.qty) or 1))
                local uPrice = math.floor(tonumber(item.unitPrice) or 0)
                local lineSum = uPrice * q
                local isSelected = (tableSelectedPartIndex == item.partIdx and tableSetIndex == item.setIdx)

                imgui.PushIDStr("qt_col_card_" .. idx)
                if isSelected then
                    imgui.PushStyleColor(imgui.Col.Border, COL_MAGENTA)
                    imgui.PushStyleColor(imgui.Col.ChildBg, imgui.ImVec4(0.160, 0.065, 0.145, 0.98))
                else
                    imgui.PushStyleColor(imgui.Col.Border, imgui.ImVec4(0.18, 0.22, 0.32, 0.26))
                    imgui.PushStyleColor(imgui.Col.ChildBg, COL_BG_TILE)
                end

                imgui.BeginChild("##qt_slot_item_" .. idx, imgui.ImVec2(cardW, cardH), true, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
                    local dl = imgui.GetWindowDrawList()
                    local cp = imgui.GetWindowPos()
                    local cs = imgui.GetWindowSize()
                    local barCol = imgui.ColorConvertFloat4ToU32(isSelected and COL_MAGENTA or COL_CYAN)
                    dl:AddRectFilled(imgui.ImVec2(cp.x, cp.y + 4), imgui.ImVec2(cp.x + 3, cp.y + cs.y - 4), barCol, 2.0)

                    local iconSize = 34
                    local iconX = math.floor((cardW - iconSize) * 0.5)
                    imgui.SetCursorPosX(iconX)
                    drawPartIcon(item.setIdx, item.partIdx, iconSize, iconSize, nil)

                    imgui.TextColored(COL_TXT_HI, u8(string.format("%s x%d", tostring(item.partName), q)))
                    imgui.TextColored(COL_MINT, u8(formatMoney(lineSum)))

                    if imgui.IsWindowHovered() then
                        if imgui.IsMouseClicked(0) then
                            tableSelectedPartIndex = item.partIdx
                        elseif imgui.IsMouseClicked(1) then
                            removeIdx = idx
                        end
                    end
                imgui.EndChild()

                imgui.PopStyleColor(2)
                imgui.PopID()
                shown = shown + 1
            end

            if removeIdx then
                table.remove(tableCollectionItems, removeIdx)
            end

            imgui.Spacing()
            imgui.TextColored(COL_TXT_LO, u8"ЛКМ — выбрать, ПКМ по карточке — убрать")
        end

        if curSet then
            imgui.Spacing()
            imgui.TextColored(COL_TXT_MID, u8("Сет: " .. tostring(curSet.setLabel or curSet.name)))
        end
    imgui.EndChild()
end

local function renderPriceTableTab(availW, bodyH)
    imgui.TextColored(COL_CYAN, u8"НАБОР")
    for i, set in ipairs(collectionSets) do
        if i > 1 then imgui.SameLine() end
        local isCur = (tableSetIndex == i)
        if isCur then
            imgui.PushStyleColor(imgui.Col.Button, COL_MAGENTA_S)
            imgui.PushStyleColor(imgui.Col.Text, COL_MAGENTA)
            imgui.PushStyleColor(imgui.Col.Border, COL_MAGENTA)
        else
            imgui.PushStyleColor(imgui.Col.Border, imgui.ImVec4(0.18, 0.22, 0.32, 0.25))
        end
        if imgui.SmallButton(u8(tostring(set.setLabel or set.name)) .. "##qt_set_" .. i) then
            tableSetIndex = i
            tableSelectedPartIndex = 1
            tableScrollTarget = 0.0
        end
        imgui.PopStyleColor(isCur and 3 or 1)
    end

    imgui.Spacing()
    imgui.PushItemWidth(240)
    imgui.InputTextWithHint("##qt_search", u8"Фильтр по названию элемента...", tableSearchBuffer, 128)
    imgui.PopItemWidth()
    imgui.SameLine()
    imgui.TextColored(COL_MAGENTA, u8"КЛИК ПО ЦЕНЕ = В СБОР")
    imgui.SameLine()
    if imgui.SmallButton(u8"Обновить цены##qt_sync") then
        syncPricesNow()
    end
    imgui.SameLine()
    renderSyncStatusPill()

    local curSet = collectionSets[tableSetIndex]
    if not curSet then return end

    local rCols = getSetRatingColumns(curSet)
    local colPhotoW = 54.0
    local colNameW = 195.0
    local colRatingW = 146.0
    local totalCanvasW = colPhotoW + colNameW + (#rCols * colRatingW) + 32.0

    imgui.Spacing()
    imgui.TextColored(COL_TXT_MID, u8(string.format("Тиров: %d", #rCols)))
    imgui.SameLine()
    if imgui.SmallButton(u8"|<<##qt_s_start") then tableScrollTarget = 0.0 end
    imgui.SameLine()
    if imgui.SmallButton(u8"<<##qt_s_left") then tableScrollTarget = "prev" end
    imgui.SameLine()
    if imgui.SmallButton(u8">>##qt_s_right") then tableScrollTarget = "next" end
    imgui.SameLine()
    if imgui.SmallButton(u8">>|##qt_s_end") then tableScrollTarget = 999999.0 end

    imgui.Spacing()
    imgui.Separator()
    imgui.Spacing()

    local contentH = bodyH - 76
    if contentH < 180 then contentH = 180 end

    local rightColW = math.max(300, math.floor(availW * 0.29))
    if rightColW > 420 then rightColW = 420 end
    local leftMatrixW = availW - rightColW - 10
    if leftMatrixW < 280 then leftMatrixW = 280 end

    local totalCols = 2 + #rCols
    local hasBeginTable = (type(imgui.BeginTable) == "function") and (type(imgui.EndTable) == "function")
    local tableFlags = getImGuiTableFlags()

    if hasBeginTable and tableFlags > 0 then
        imgui.BeginChild("##qt_table_wrap", imgui.ImVec2(leftMatrixW, contentH), true, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
            if imgui.BeginTable("##qt_smooth_table_" .. tableSetIndex, totalCols, tableFlags, imgui.ImVec2(0, 0)) then
                if type(imgui.TableSetupScrollFreeze) == "function" then
                    imgui.TableSetupScrollFreeze(2, 1)
                end
                if type(imgui.TableSetupColumn) == "function" then
                    imgui.TableSetupColumn(u8"Слот", imgui.TableColumnFlags and imgui.TableColumnFlags.WidthFixed or 0, colPhotoW)
                    imgui.TableSetupColumn(u8"Предмет", imgui.TableColumnFlags and imgui.TableColumnFlags.WidthFixed or 0, colNameW)
                    for _, rCol in ipairs(rCols) do
                        imgui.TableSetupColumn(u8("R " .. tostring(rCol.label)), imgui.TableColumnFlags and imgui.TableColumnFlags.WidthFixed or 0, colRatingW)
                    end
                end
                if type(imgui.TableHeadersRow) == "function" then
                    imgui.TableHeadersRow()
                end

                if tableScrollTarget ~= nil then
                    local curX = imgui.GetScrollX()
                    local maxX = math.max(0.0, imgui.GetScrollMaxX())
                    local goalX = curX

                    if type(tableScrollTarget) == "number" then
                        goalX = math.max(0.0, math.min(maxX, tableScrollTarget))
                    elseif tableScrollTarget == "prev" then
                        goalX = math.max(0.0, curX - colRatingW)
                    elseif tableScrollTarget == "next" then
                        goalX = math.min(maxX, curX + colRatingW)
                    end

                    local diff = goalX - curX
                    if math.abs(diff) < 1.5 then
                        imgui.SetScrollX(goalX)
                        tableScrollTarget = nil
                    else
                        imgui.SetScrollX(curX + diff * 0.28)
                    end
                end

                local rawFilter = ffi.string(tableSearchBuffer)
                local decodedFilter = ""
                pcall(function()
                    decodedFilter = u8:decode(rawFilter)
                end)
                local query = string.lower(decodedFilter or rawFilter)

                for pIdx, part in ipairs(curSet.parts) do
                    local pName = part.short or part.name
                    local fullLower = string.lower(tostring(part.name))
                    local shortLower = string.lower(tostring(pName))

                    if query == "" or string.find(fullLower, query, 1, true) or string.find(shortLower, query, 1, true) then
                        imgui.PushIDStr("qt_trow_" .. tableSetIndex .. "_" .. pIdx)
                        imgui.TableNextRow(0, 34.0)

                        imgui.TableNextColumn()
                        drawPartIcon(tableSetIndex, pIdx, 26, 26, nil)

                        imgui.TableNextColumn()
                        imgui.SetCursorPosY(imgui.GetCursorPosY() + 4)
                        imgui.TextColored(COL_TXT_HI, u8(string.format("%02d. %s", pIdx, tostring(pName))))

                        for cIdx, rCol in ipairs(rCols) do
                            imgui.TableNextColumn()
                            local val = getPriceForExactRating(tableSetIndex, pIdx, rCol.rating)
                            if val > 0 then
                                imgui.PushStyleColor(imgui.Col.Button, COL_BG_TILE)
                                imgui.PushStyleColor(imgui.Col.ButtonHovered, COL_BG_TILE_H)
                                imgui.PushStyleColor(imgui.Col.ButtonActive, COL_MAGENTA_S)
                                imgui.PushStyleColor(imgui.Col.Text, COL_MINT)
                                if imgui.SmallButton(u8(formatMoney(val) .. "##qt_price_" .. pIdx .. "_" .. cIdx)) then
                                    addCollectionPriceItem(tableSetIndex, pIdx, rCol.label, val)
                                end
                                imgui.PopStyleColor(4)
                            else
                                imgui.SetCursorPosY(imgui.GetCursorPosY() + 4)
                                imgui.TextColored(COL_TXT_LO, u8"—")
                            end
                        end

                        imgui.PopID()
                    end
                end

                imgui.EndTable()
            end
        imgui.EndChild()
    else
        if imgui.BeginChild("##qt_legacy_outer", imgui.ImVec2(leftMatrixW, contentH), true, imgui.WindowFlags.HorizontalScrollbar) then
            if tableScrollTarget ~= nil then
                local curX = imgui.GetScrollX()
                local maxX = math.max(0.0, imgui.GetScrollMaxX())
                local goalX = curX

                if type(tableScrollTarget) == "number" then
                    goalX = math.max(0.0, math.min(maxX, tableScrollTarget))
                elseif tableScrollTarget == "prev" then
                    goalX = math.max(0.0, curX - colRatingW)
                elseif tableScrollTarget == "next" then
                    goalX = math.min(maxX, curX + colRatingW)
                end

                local diff = goalX - curX
                if math.abs(diff) < 1.5 then
                    imgui.SetScrollX(goalX)
                    tableScrollTarget = nil
                else
                    imgui.SetScrollX(curX + diff * 0.28)
                end
            end

            if imgui.BeginChild("##qt_legacy_inner", imgui.ImVec2(totalCanvasW, -1), false) then
                imgui.Columns(totalCols, "##qt_legacy_cols_" .. tableSetIndex, true)
                imgui.SetColumnWidth(0, colPhotoW)
                imgui.SetColumnWidth(1, colNameW)
                for cIdx = 1, #rCols do
                    imgui.SetColumnWidth(1 + cIdx, colRatingW)
                end

                imgui.TextColored(COL_CYAN, u8"Слот"); imgui.NextColumn()
                imgui.TextColored(COL_CYAN, u8"Предмет"); imgui.NextColumn()
                for _, rCol in ipairs(rCols) do
                    imgui.TextColored(COL_MAGENTA, u8("R " .. tostring(rCol.label)))
                    imgui.NextColumn()
                end
                imgui.Separator()

                local rawFilter = ffi.string(tableSearchBuffer)
                local decodedFilter = ""
                pcall(function()
                    decodedFilter = u8:decode(rawFilter)
                end)
                local query = string.lower(decodedFilter or rawFilter)

                for pIdx, part in ipairs(curSet.parts) do
                    local pName = part.short or part.name
                    local fullLower = string.lower(tostring(part.name))
                    local shortLower = string.lower(tostring(pName))

                    if query == "" or string.find(fullLower, query, 1, true) or string.find(shortLower, query, 1, true) then
                        imgui.PushIDStr("qt_lrow_" .. tableSetIndex .. "_" .. pIdx)

                        drawPartIcon(tableSetIndex, pIdx, 26, 26, nil)
                        imgui.NextColumn()

                        imgui.SetCursorPosY(imgui.GetCursorPosY() + 4)
                        imgui.TextColored(COL_TXT_HI, u8(string.format("%02d. %s", pIdx, tostring(pName))))
                        imgui.NextColumn()

                        for cIdx, rCol in ipairs(rCols) do
                            local val = getPriceForExactRating(tableSetIndex, pIdx, rCol.rating)
                            if val > 0 then
                                imgui.PushStyleColor(imgui.Col.Button, COL_BG_TILE)
                                imgui.PushStyleColor(imgui.Col.ButtonHovered, COL_BG_TILE_H)
                                imgui.PushStyleColor(imgui.Col.ButtonActive, COL_MAGENTA_S)
                                imgui.PushStyleColor(imgui.Col.Text, COL_MINT)
                                if imgui.SmallButton(u8(formatMoney(val) .. "##qt_price_" .. pIdx .. "_" .. cIdx)) then
                                    addCollectionPriceItem(tableSetIndex, pIdx, rCol.label, val)
                                end
                                imgui.PopStyleColor(4)
                            else
                                imgui.SetCursorPosY(imgui.GetCursorPosY() + 4)
                                imgui.TextColored(COL_TXT_LO, u8"—")
                            end
                            imgui.NextColumn()
                        end

                        imgui.Separator()
                        imgui.PopID()
                    end
                end

                imgui.Columns(1)
            end
            imgui.EndChild()
        end
        imgui.EndChild()
    end

    imgui.SameLine()

    renderPriceTabCollectionBlock(rightColW, contentH)
end

local function drawInspectorTabButton(label, tabId)
    local active = (inspectorTab == tabId)
    if active then
        imgui.PushStyleColor(imgui.Col.Button, COL_CYAN_SOFT)
        imgui.PushStyleColor(imgui.Col.Text, COL_CYAN)
        imgui.PushStyleColor(imgui.Col.Border, COL_CYAN)
    else
        imgui.PushStyleColor(imgui.Col.Border, imgui.ImVec4(0.18, 0.22, 0.32, 0.25))
    end
    if imgui.SmallButton(u8(label .. "##insp_tab_" .. tabId)) then
        inspectorTab = tabId
    end
    imgui.PopStyleColor(active and 3 or 1)
end

local function renderPartInspector(setIdx, setData, partIdx)
    local part = setData.parts[partIdx]
    if not part then return end

    local enabled = partEnabled[setIdx][partIdx]

    drawInspectorTabButton("Предмет", 1)
    imgui.SameLine()
    drawInspectorTabButton("Бонусы", 2)
    imgui.SameLine()
    drawInspectorTabButton("Свойства", 3)

    imgui.Spacing()
    imgui.Separator()
    imgui.Spacing()

    if inspectorTab == 1 then
        imgui.TextColored(COL_TXT_HI, u8(part.short or part.name))
        imgui.SameLine()
        imgui.TextColored(enabled and COL_MINT or COL_RED, u8(enabled and "[ON]" or "[OFF]"))
        imgui.TextColored(COL_TXT_MID, u8(part.name))

        imgui.Spacing()

        drawPartIcon(setIdx, partIdx, 82, 82, "  NO IMG")

        imgui.SameLine()

        imgui.BeginChild("##part_edit_box", imgui.ImVec2(-1, 82), false, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
            local btnLabel = enabled and "Включён в сет##pt_toggle" or "Выключен из сета##pt_toggle"
            if enabled then
                imgui.PushStyleColor(imgui.Col.Button, imgui.ImVec4(0.120, 0.960, 0.640, 0.16))
                imgui.PushStyleColor(imgui.Col.Text, COL_MINT)
                imgui.PushStyleColor(imgui.Col.Border, imgui.ImVec4(0.120, 0.960, 0.640, 0.55))
            else
                imgui.PushStyleColor(imgui.Col.Border, imgui.ImVec4(0.25, 0.28, 0.36, 0.40))
            end
            if imgui.Button(u8(btnLabel), imgui.ImVec2(-1, 26)) then
                setPartEnabledValue(setIdx, partIdx, not enabled)
            end
            imgui.PopStyleColor(enabled and 3 or 1)

            imgui.Spacing()
            imgui.TextColored(COL_TXT_MID, u8("Рейтинг:"))
            imgui.SameLine()
            imgui.PushItemWidth(-1)
            if not partRatingBuffers[setIdx] or not partRatingBuffers[setIdx][partIdx] then
                syncPartBuffer(setIdx, partIdx)
            end
            if imgui.InputInt("##insp_rating_in", partRatingBuffers[setIdx][partIdx], 0, 0) then
                setPartRatingValue(setIdx, partIdx, partRatingBuffers[setIdx][partIdx][0])
            end
            imgui.PopItemWidth()
        imgui.EndChild()

        if setData.ratingTiers and #setData.ratingTiers > 0 then
            imgui.Spacing()
            imgui.TextColored(COL_CYAN, u8"Быстрый пресет рейтинга:")
            for idx, t in ipairs(setData.ratingTiers) do
                if (idx - 1) % 3 ~= 0 then
                    imgui.SameLine()
                end
                if imgui.SmallButton(u8(t.label .. "##insp_tier_" .. setIdx .. "_" .. partIdx .. "_" .. idx)) then
                    setPartRatingValue(setIdx, partIdx, t.min)
                end
            end

            imgui.Spacing()
            imgui.TextColored(COL_MAGENTA, u8"Цены по тирам:")
            local hasPrice = false
            for _, t in ipairs(setData.ratingTiers) do
                local pVal = getPriceForExactRating(setIdx, partIdx, t.min)
                if pVal > 0 then
                    if hasPrice then imgui.SameLine() end
                    imgui.TextColored(COL_MINT, u8(string.format("%s: %s", t.label, formatMoney(pVal))))
                    hasPrice = true
                end
            end
            if not hasPrice then
                imgui.TextColored(COL_TXT_LO, u8("Нет цены в прайсе"))
            end
        end

    elseif inspectorTab == 2 then
        if setData.calcType == "devil_rating" then
            imgui.TextColored(COL_MAGENTA, u8"МОДИФИКАТОРЫ ЗАРПЛАТЫ")
            imgui.Spacing()

            local chainChk = imgui.new.bool(devilGangChainEnabled[0])
            if imgui.Checkbox(u8"Золотая гангстерская цепь (+17%)##d_chain", chainChk) then
                devilGangChainEnabled[0] = chainChk[0]
                saveSettingsToIni()
            end

            local vetChk = imgui.new.bool(devilVeteranCertEnabled[0])
            if imgui.Checkbox(u8"Грамота ветеранов (+11%)##d_vet", vetChk) then
                devilVeteranCertEnabled[0] = vetChk[0]
                saveSettingsToIni()
            end

            local hotelChk = imgui.new.bool(devilHotelEnabled[0])
            if imgui.Checkbox(u8"Отель (+10%)##d_hotel", hotelChk) then
                devilHotelEnabled[0] = hotelChk[0]
                saveSettingsToIni()
            end

            local spaceChk = imgui.new.bool(devilSpaceHouseEnabled[0])
            if imgui.Checkbox(u8"Проживание в космо доме (+10%)##d_space", spaceChk) then
                devilSpaceHouseEnabled[0] = spaceChk[0]
                saveSettingsToIni()
            end

            imgui.TextColored(COL_TXT_MID, u8"Охранник:")
            imgui.SameLine()
            if not devilGuardComboItems then initGuardComboItems() end
            imgui.PushItemWidth(-1)
            if imgui.Combo("##devil_guard_combo", devilGuardIndex, devilGuardComboItems, #devilGuardOptions) then
                saveSettingsToIni()
            end
            imgui.PopItemWidth()

            local sm = computeShadowMoonBonus()
            imgui.Spacing()
            imgui.Separator()
            imgui.Spacing()

            local smEn = imgui.new.bool(shadowMoonEnabled[0])
            if imgui.Checkbox(u8"Shadow Moon (ID 1106)##sm_use_chk", smEn) then
                shadowMoonEnabled[0] = smEn[0]
                saveSettingsToIni()
            end
            imgui.SameLine()
            imgui.TextColored(COL_VIOLET, u8("Верность " .. sm.loyaltyText))

            if shadowMoonEnabled[0] then
                imgui.TextColored(COL_TXT_MID, u8("Совпали по цвету (1..6):"))
                for i, cPart in ipairs(shadowMoonColorParts) do
                    if (i - 1) % 2 ~= 0 then imgui.SameLine() end
                    local cBool = imgui.new.bool(shadowMoonColorMatch[i][0])
                    if imgui.Checkbox(u8(cPart.label .. "##sm_c_" .. i), cBool) then
                        shadowMoonColorMatch[i][0] = cBool[0]
                        saveSettingsToIni()
                    end
                end

                imgui.Spacing()
                imgui.TextWrapped(u8(string.format("+%d защ, +%d реген, +%d урон, +%d крит, +%d HP, +%d броня, +%d оглуш, +%d защ.огл",
                    sm.def, sm.regen, sm.dmg, sm.crit, sm.hp, sm.armor, sm.stun, sm.antiStun)))
                imgui.TextColored(COL_CYAN,
                    u8(string.format("+%d%% ЗП банда  |  +%d%% Кодекс", sm.gangSalaryPct, sm.codeRewardPct)))
                imgui.TextColored(COL_TXT_MID, u8(string.format("+%d мат/респ  |  +%d див. дог. / PayDay", sm.paydayMat, sm.paydayDiv)))
            else
                imgui.TextColored(COL_TXT_LO, u8("Скин Shadow Moon выключен"))
            end
        else
            imgui.TextWrapped(u8("Для набора «" .. setData.setLabel .. "» дополнительные модификаторы зарплаты не требуются."))
            imgui.Spacing()
            imgui.TextColored(COL_CYAN, u8("Активный расчёт: " .. setData.calcType))
        end

    elseif inspectorTab == 3 then
        imgui.TextColored(COL_CYAN, u8("СВОЙСТВА И ОСОБЕННОСТИ СЕТА"))
        imgui.Spacing()
        if setData.perks and #setData.perks > 0 then
            for _, perk in ipairs(setData.perks) do
                imgui.TextColored(COL_MAGENTA, u8"¦")
                imgui.SameLine()
                imgui.TextWrapped(u8(perk))
                imgui.Spacing()
            end
        end
    end
end

local function renderAssembledGridWindow(resX, resY, curSet)
    local panelW = 328
    local panelH = 576
    local posX = resX / 2 + 304
    local posY = resY / 2 - panelH / 2

    imgui.SetNextWindowPos(imgui.ImVec2(posX, posY), imgui.Cond.FirstUseEver)
    imgui.SetNextWindowSize(imgui.ImVec2(panelW, panelH), imgui.Cond.FirstUseEver)

    if imgui.Begin(u8"LOADOUT  •  АКТИВНЫЙ СЛОТ-БЛОК##assembled_panel", nil, imgui.WindowFlags.NoCollapse) then
        drawTopDualGlowBar()
        local stats = computeAssembledStats(selectedSetIndex, curSet)

        imgui.TextColored(COL_CYAN, u8(string.upper(curSet.setLabel)))
        imgui.SameLine()
        imgui.TextColored(COL_MAGENTA, u8(string.format("[%d/%d]", stats.enabledCount, stats.totalParts)))

        if curSet.calcType == "punk" then
            imgui.Spacing()
            imgui.PushItemWidth(120)
            imgui.SliderInt(u8"Дни##grid_pnk_days", calcPunkDays, 1, 7)
            imgui.PopItemWidth()
            imgui.SameLine()
            imgui.RadioButtonIntPtr(u8"Баз##gp0", calcPunkPaint, 0)
            imgui.SameLine()
            imgui.RadioButtonIntPtr(u8"W##gp1", calcPunkPaint, 1)
            imgui.SameLine()
            imgui.RadioButtonIntPtr(u8"B##gp2", calcPunkPaint, 2)
        elseif curSet.calcType == "devil_rating" then
            imgui.Spacing()
            imgui.TextColored(COL_TXT_MID, u8("Базовая ЗП (30 мин):"))
            imgui.PushItemWidth(-1)
            if imgui.InputInt("##devil_base_sal", devilSalaryInput, 0, 0) then
                if devilSalaryInput[0] < 0 then devilSalaryInput[0] = 0 end
                saveSettingsToIni()
            end
            imgui.PopItemWidth()

            imgui.TextColored(COL_TXT_MID, u8("Талон:"))
            imgui.SameLine()
            if imgui.SmallButton((devilTicketMult[0] == 1 and "[x1]" or "x1") .. "##mult_1") then devilTicketMult[0] = 1; saveSettingsToIni() end
            imgui.SameLine()
            if imgui.SmallButton((devilTicketMult[0] == 3 and "[x3]" or "x3") .. "##mult_3") then devilTicketMult[0] = 3; saveSettingsToIni() end
            imgui.SameLine()
            if imgui.SmallButton((devilTicketMult[0] == 4 and "[x4]" or "x4") .. "##mult_4") then devilTicketMult[0] = 4; saveSettingsToIni() end

            imgui.SameLine()
            imgui.PushItemWidth(52)
            if imgui.InputInt("##devil_hours_in", devilHoursPerDay, 0, 0) then
                if devilHoursPerDay[0] < 1 then devilHoursPerDay[0] = 1 end
                if devilHoursPerDay[0] > 24 then devilHoursPerDay[0] = 24 end
                saveSettingsToIni()
            end
            imgui.PopItemWidth()
            imgui.SameLine()
            imgui.TextColored(COL_TXT_MID, u8"ч/д")

            imgui.TextColored(COL_MINT,
                u8(string.format("PD (x%d): %s  •  Час: %s", stats.ticketMult, formatMoney(stats.paydaySalary), formatMoney(stats.hourlySalary))))
            imgui.TextColored(COL_TXT_MID, u8(string.format("День (%dч): %s  •  Нед.: %s", stats.hoursPerDay, formatMoney(stats.dailySalary), formatMoney(stats.weeklySalary))))
        end

        imgui.Spacing()
        imgui.Separator()
        imgui.Spacing()

        local reserveH = 26
        local regionH = imgui.GetContentRegionAvail().y - reserveH
        if regionH < 120 then regionH = 120 end

        imgui.BeginChild("##active_parts_grid", imgui.ImVec2(-1, regionH), true)
            local cols = 3
            local availGridW = imgui.GetContentRegionAvail().x
            local spacingX = imgui.GetStyle().ItemSpacing.x
            local cardW = math.floor((availGridW - spacingX * (cols - 1)) / cols)
            if cardW < 82 then cardW = 82 end
            local cardH = 94
            local shown = 0

            for idx, part in ipairs(curSet.parts) do
                if partEnabled[selectedSetIndex][idx] then
                    if shown > 0 and (shown % cols) ~= 0 then imgui.SameLine() end

                    local rVal = partRatings[selectedSetIndex][idx] or (curSet.defaultRating or 1000)
                    local tier = curSet.ratingTiers and resolveRatingTier(curSet.ratingTiers, rVal) or nil
                    local isSelected = (selectedPartIndex == idx)

                    imgui.PushIDStr("grid_slot_" .. selectedSetIndex .. "_" .. idx)
                    if isSelected then
                        imgui.PushStyleColor(imgui.Col.Border, COL_MAGENTA)
                        imgui.PushStyleColor(imgui.Col.ChildBg, imgui.ImVec4(0.160, 0.065, 0.145, 0.98))
                    else
                        imgui.PushStyleColor(imgui.Col.Border, imgui.ImVec4(0.18, 0.22, 0.32, 0.26))
                        imgui.PushStyleColor(imgui.Col.ChildBg, COL_BG_TILE)
                    end

                    imgui.BeginChild("##slot_card_" .. idx, imgui.ImVec2(cardW, cardH), true, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
                        local dl = imgui.GetWindowDrawList()
                        local cp = imgui.GetWindowPos()
                        local cs = imgui.GetWindowSize()
                        local barCol = imgui.ColorConvertFloat4ToU32(isSelected and COL_MAGENTA or COL_CYAN)
                        dl:AddRectFilled(imgui.ImVec2(cp.x, cp.y + 4), imgui.ImVec2(cp.x + 3, cp.y + cs.y - 4), barCol, 2.0)

                        local iconSize = 36
                        local iconX = math.floor((cardW - iconSize) * 0.5)

                        imgui.SetCursorPosX(iconX)
                        drawPartIcon(selectedSetIndex, idx, iconSize, iconSize, nil)

                        imgui.TextColored(isSelected and COL_TXT_HI or COL_TXT_HI, u8(part.short or part.name))
                        imgui.TextColored(isSelected and COL_MAGENTA or COL_CYAN, u8(tier and tier.label or tostring(rVal)))

                        if imgui.IsWindowHovered() and imgui.IsMouseClicked(0) then
                            selectedPartIndex = idx
                        end
                    imgui.EndChild()

                    imgui.PopStyleColor(2)
                    imgui.PopID()

                    shown = shown + 1
                end
            end

            if shown == 0 then
                imgui.Spacing()
                imgui.TextColored(COL_TXT_LO, u8"Нет активных элементов")
            end
        imgui.EndChild()

        imgui.Spacing()

        imgui.TextColored(COL_TXT_MID, u8"Прайс:")
        imgui.SameLine()
        renderSyncStatusPill()
        imgui.SameLine()
        imgui.TextColored(COL_TXT_LO, u8("• " .. autoUpdateStatus))
    end
    imgui.End()
end

imgui.OnInitialize(function()
    imgui.GetIO().IniFilename = nil
    initGuardComboItems()
    initPartsState()
    loadAllTextures()
    applyTheme()
end)

local mainFrame = imgui.OnFrame(
    function() return renderWindow[0] end,
    function()
        local resX, resY = getScreenResolution()
        local initW = (activeWorkspaceTab == 2) and 1120 or 876
        local initH = 576

        imgui.SetNextWindowPos(imgui.ImVec2(resX / 2 - 120, resY / 2), imgui.Cond.FirstUseEver, imgui.ImVec2(0.5, 0.5))
        imgui.SetNextWindowSize(imgui.ImVec2(initW, initH), imgui.Cond.FirstUseEver)
        if type(imgui.SetNextWindowSizeConstraints) == "function" then
            imgui.SetNextWindowSizeConstraints(imgui.ImVec2(680, 420), imgui.ImVec2(resX * 0.96, resY * 0.94))
        end

        if imgui.Begin(u8"CYBER HUD  •  СЕТ-КОНСТРУКТОР v7.4", renderWindow, imgui.WindowFlags.NoCollapse) then
            drawTopDualGlowBar()

            if activeWorkspaceTab == 1 then
                imgui.PushStyleColor(imgui.Col.Button, COL_CYAN_SOFT)
                imgui.PushStyleColor(imgui.Col.Text, COL_CYAN)
            else
                imgui.PushStyleColor(imgui.Col.Button, COL_BG_TILE)
                imgui.PushStyleColor(imgui.Col.Text, COL_TXT_MID)
            end
            if imgui.SmallButton(u8"Конструктор##ws_tab_1") then
                activeWorkspaceTab = 1
            end
            imgui.PopStyleColor(2)

            imgui.SameLine()

            if activeWorkspaceTab == 2 then
                imgui.PushStyleColor(imgui.Col.Button, COL_MAGENTA_S)
                imgui.PushStyleColor(imgui.Col.Text, COL_MAGENTA)
            else
                imgui.PushStyleColor(imgui.Col.Button, COL_BG_TILE)
                imgui.PushStyleColor(imgui.Col.Text, COL_TXT_MID)
            end
            if imgui.SmallButton(u8"Таблица цен##ws_tab_2") then
                activeWorkspaceTab = 2
                tableSetIndex = selectedSetIndex
                tableScrollTarget = 0.0
                syncPricesNow()
            end
            imgui.PopStyleColor(2)

            imgui.SameLine()
            if imgui.SmallButton(u8"Проверить обнову##chk_upd_btn") then
                checkAutoUpdate(false)
            end
            imgui.SameLine()
            imgui.TextColored(COL_TXT_MID, u8(autoUpdateStatus))

            imgui.Spacing()

            local availW, availH = imgui.GetContentRegionAvail().x, imgui.GetContentRegionAvail().y
            local bodyH = availH
            if bodyH < 220 then bodyH = 220 end

            if activeWorkspaceTab == 2 then
                renderPriceTableTab(availW, bodyH)
            else
                local leftW = 182
                local rightW = availW - leftW - 10

                imgui.BeginChild("##sets_nav", imgui.ImVec2(leftW, bodyH), true)
                    imgui.TextColored(COL_CYAN, u8"КАТАЛОГ")
                    imgui.SameLine()
                    imgui.TextColored(COL_TXT_MID, u8(tostring(#collectionSets)))
                    imgui.Spacing()

                    imgui.PushItemWidth(-1)
                    imgui.InputTextWithHint("##set_filter", u8"Найти сет...", searchBuffer, 128)
                    imgui.PopItemWidth()
                    imgui.Spacing()
                    imgui.Separator()
                    imgui.Spacing()

                    local query = string.lower(u8:decode(ffi.string(searchBuffer)))
                    for i, set in ipairs(collectionSets) do
                        if query == "" or string.find(string.lower(set.name), query, 1, true) then
                            local active = (selectedSetIndex == i)
                            if active then
                                imgui.PushStyleColor(imgui.Col.Header, COL_MAGENTA_S)
                                imgui.PushStyleColor(imgui.Col.Text, COL_MAGENTA)
                            else
                                imgui.PushStyleColor(imgui.Col.Text, COL_TXT_HI)
                            end
                            if imgui.Selectable(u8(set.name) .. "##set_sel_" .. i, active, 0, imgui.ImVec2(0, 25)) then
                                selectedSetIndex = i
                                selectedPartIndex = 1
                            end
                            imgui.PopStyleColor(active and 2 or 1)
                        end
                    end
                imgui.EndChild()

                imgui.SameLine()

                imgui.BeginChild("##builder_main", imgui.ImVec2(rightW, bodyH), false, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
                    local currentSet = collectionSets[selectedSetIndex]
                    if currentSet then
                        local hasManyTiers = currentSet.ratingTiers and (#currentSet.ratingTiers > 6)
                        local topBarH = hasManyTiers and 88 or 64
                        local listAreaH = bodyH - topBarH - 8
                        if listAreaH < 140 then listAreaH = 140 end

                        imgui.BeginChild("##top_controls", imgui.ImVec2(rightW, topBarH), true, imgui.WindowFlags.NoScrollbar + imgui.WindowFlags.NoScrollWithMouse)
                            imgui.TextColored(COL_TXT_HI, u8(currentSet.name))
                            imgui.SameLine()
                            imgui.TextColored(COL_CYAN, u8("/ " .. currentSet.tag))
                            imgui.SameLine()
                            if imgui.SmallButton(u8"Вкл. все##all_on") then setAllPartsEnabled(selectedSetIndex, true) end
                            imgui.SameLine()
                            if imgui.SmallButton(u8"Выкл. все##all_off") then setAllPartsEnabled(selectedSetIndex, false) end
                            imgui.SameLine()
                            imgui.PushStyleColor(imgui.Col.Button, COL_CYAN_SOFT)
                            imgui.PushStyleColor(imgui.Col.Text, COL_CYAN)
                            if imgui.SmallButton(u8"Обновить цены##sync_now") then syncPricesNow() end
                            imgui.PopStyleColor(2)

                            if currentSet.ratingTiers and #currentSet.ratingTiers > 0 then
                                imgui.Spacing()
                                imgui.TextColored(COL_TXT_MID, u8"Всем тир:")
                                for tIdx, t in ipairs(currentSet.ratingTiers) do
                                    if ((tIdx - 1) % 6) ~= 0 then
                                        imgui.SameLine()
                                    elseif tIdx > 1 then
                                        imgui.Spacing()
                                        imgui.SetCursorPosX(imgui.GetCursorPosX() + 68)
                                    end
                                    if imgui.SmallButton(u8(t.label .. "##mass_rt_" .. selectedSetIndex .. "_" .. tIdx)) then
                                        applyRatingToAllParts(selectedSetIndex, t.min)
                                    end
                                end
                            end
                        imgui.EndChild()

                        imgui.Spacing()

                        local listW = math.floor(rightW * 0.56)
                        local inspW = rightW - listW - 8

                        imgui.BeginChild("##parts_list_box", imgui.ImVec2(listW, listAreaH), true)
                            for idx, part in ipairs(currentSet.parts) do
                                local isSel = (selectedPartIndex == idx)
                                local isEn = partEnabled[selectedSetIndex][idx]
                                local rVal = partRatings[selectedSetIndex][idx]
                                local tier = currentSet.ratingTiers and resolveRatingTier(currentSet.ratingTiers, rVal) or nil

                                imgui.PushIDStr("row_" .. selectedSetIndex .. "_" .. idx)

                                local chk = imgui.new.bool(isEn)
                                if imgui.Checkbox("##chk", chk) then
                                    setPartEnabledValue(selectedSetIndex, idx, chk[0])
                                end
                                imgui.SameLine()

                                local rowBg = isSel and COL_MAGENTA_S or COL_BG_TILE
                                local rowTxt = not isEn and COL_TXT_LO or (isSel and COL_MAGENTA or COL_TXT_HI)

                                local btnW = listW - 170
                                if btnW < 76 then btnW = 76 end

                                imgui.PushStyleColor(imgui.Col.Button, rowBg)
                                imgui.PushStyleColor(imgui.Col.ButtonHovered, COL_BG_TILE_H)
                                imgui.PushStyleColor(imgui.Col.ButtonActive, COL_MAGENTA_S)
                                imgui.PushStyleColor(imgui.Col.Text, rowTxt)
                                imgui.PushStyleColor(imgui.Col.Border, isSel and COL_MAGENTA or imgui.ImVec4(0.18, 0.22, 0.32, 0.24))

                                if imgui.Button(u8(string.format("%02d. %s", idx, part.short or part.name)) .. "##p_btn", imgui.ImVec2(btnW, 25)) then
                                    selectedPartIndex = idx
                                end
                                imgui.PopStyleColor(5)

                                imgui.SameLine()
                                imgui.PushItemWidth(54)
                                if not partRatingBuffers[selectedSetIndex] or not partRatingBuffers[selectedSetIndex][idx] then
                                    syncPartBuffer(selectedSetIndex, idx)
                                end
                                if imgui.InputInt("##r_in", partRatingBuffers[selectedSetIndex][idx], 0, 0) then
                                    setPartRatingValue(selectedSetIndex, idx, partRatingBuffers[selectedSetIndex][idx][0])
                                    selectedPartIndex = idx
                                end
                                imgui.PopItemWidth()

                                if tier then
                                    imgui.SameLine()
                                    imgui.TextColored(isSel and COL_CYAN or COL_TXT_MID, u8(tier.label))
                                end

                                imgui.PopID()
                            end
                        imgui.EndChild()

                        imgui.SameLine()

                        imgui.BeginChild("##part_insp_box", imgui.ImVec2(inspW, listAreaH), true)
                            renderPartInspector(selectedSetIndex, currentSet, selectedPartIndex)
                        imgui.EndChild()
                    end
                imgui.EndChild()
            end

            imgui.End()
        end

        local curSet = collectionSets[selectedSetIndex]
        if curSet and activeWorkspaceTab == 1 then
            renderAssembledGridWindow(resX, resY, curSet)
        end
    end
)

function main()
    while not isSampAvailable() do wait(100) end

    checkAutoUpdate(true)

    sampRegisterChatCommand("csets", function()
        renderWindow[0] = not renderWindow[0]
        if renderWindow[0] then
            checkAutoUpdate(true)
            syncPricesNow()
        end
    end)

    sampAddChatMessage("{00E6FF}[CYBER HUD] {FFFFFF}Загружено (v" .. SCRIPT_VERSION .. "). Меню: {00E6FF}/csets", -1)
    wait(-1)
end