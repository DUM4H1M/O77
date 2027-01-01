Config = {}

-- The roles, in the order the form shows them. The picture of each is ui/roles/<id>.png (300 x 400);
-- replace the file to change the picture. Never rename an id: it is saved on every character.
--
-- kit = the starting items: { item = the item's id, count = how many }. Items can come from OPX//77
-- (weapon_lexington, weapon_unity, weapon_copperhead, weapon_carnage, weapon_katana, ammo_handgun,
-- ammo_rifle, ammo_shotgun, bandage, medkit, water, soda, coffee, bread, sandwich, noodles) or from
-- Config.items below. Everyone also gets the ID card, water and bread that OPX//77 gives.
Config.roles = {
    {
        id = 'solo', name = 'Solo', color = '#ff4b55', tagline = 'Hired muscle',
        text = 'The one who walks in first. Solos clear out guards, hold the line when a job goes loud, and keep the rest of the crew alive.',
        kit = { { item = 'weapon_copperhead' }, { item = 'ammo_rifle', count = 90 }, { item = 'bandage', count = 2 } },
    },
    {
        id = 'tech', name = 'Tech', color = '#ffb02e', tagline = 'Builder and breaker',
        text = 'If it has a wire or a lock, a Tech can open it or fix it. They cut the power, silence alarms and get jammed doors moving.',
        kit = { { item = 'role_toolkit' }, { item = 'weapon_lexington' }, { item = 'ammo_handgun', count = 30 } },
    },
    {
        id = 'media', name = 'Media', color = '#c77dff', tagline = 'Truth for sale',
        text = 'Medias go where the story is. They film the evidence, dig up what people want buried, and sell it to whoever pays.',
        kit = { { item = 'role_camera' }, { item = 'role_presspass' }, { item = 'coffee', count = 2 } },
    },
    {
        id = 'netrunner', name = 'Netrunner', color = '#35f0c5', tagline = 'Ghost in the system',
        text = 'Netrunners fight with code. They breach terminals, steal data and turn a building against the people inside it.',
        kit = { { item = 'role_cyberdeck' }, { item = 'weapon_lexington' }, { item = 'ammo_handgun', count = 30 } },
    },
    {
        id = 'medtech', name = 'Medtech', color = '#4fd3ff', tagline = 'The reason you wake up',
        text = 'Medtechs stabilise people who should be dead. Every crew wants one close by, and every clinic in the city pays for their hands.',
        kit = { { item = 'role_scanner' }, { item = 'medkit', count = 2 }, { item = 'bandage', count = 5 } },
    },
    {
        id = 'nomad', name = 'Nomad', color = '#ff8a3d', tagline = 'Family and open road',
        text = 'Nomads live behind the wheel. They move cargo past the checkpoints, drive the getaway, and know every road out of the city.',
        kit = { { item = 'role_roadkit' }, { item = 'weapon_unity' }, { item = 'ammo_handgun', count = 30 } },
    },
    {
        id = 'fixer', name = 'Fixer', color = '#f5d547', tagline = 'Knows a guy',
        text = 'Fixers make the city work. They find the contracts, hire the crew, set the price and take a cut from everyone involved.',
        kit = { { item = 'role_contacts' }, { item = 'weapon_unity' }, { item = 'ammo_handgun', count = 15 } },
    },
}

-- The items that belong to a role. They do nothing yet: their use comes with each role's abilities.
Config.items = {
    role_toolkit = { label = 'Tech toolkit', description = 'Cutters, probes and a soldering pen. A Tech never leaves without it.', weightG = 2000 },
    role_camera = { label = 'Field camera', description = 'A shoulder camera that saves everything it sees.', weightG = 1500 },
    role_presspass = { label = 'Press pass', description = 'Opens some doors. Closes others.', weightG = 20 },
    role_cyberdeck = { label = 'Portable cyberdeck', description = 'A worn deck with a fresh install. Enough to get started.', weightG = 900 },
    role_scanner = { label = 'Biomonitor scanner', description = 'Reads the vital signs of anyone you point it at.', weightG = 600 },
    role_roadkit = { label = 'Road repair kit', description = 'Patches, a tow strap and spare parts for a long drive.', weightG = 3000 },
    role_contacts = { label = 'Contact list', description = 'An encrypted shard full of names that owe you a call back.', weightG = 20 },
}

Config.command = 'role'           -- /role: shows your role, or opens the choice when you have none
Config.resetCommand = 'resetrole' -- /resetrole <player id|me> [reason]: staff only (right command.resetrole)

Config.text = {
    role = 'Role',
    hover = 'Move the mouse over a role to see what it is about, and click it to choose.',
    permanent = 'Your role is permanent, so choose with care.',
    startsWith = 'Starts with',
    chosen = 'Chosen',
    day = 'Day',
    month = 'Month',
    year = 'Year',
    now = 'It is currently the year %d.',
    bornBetween = 'Your character is born between %d and %d.',
    bornOn = 'Born on %d %s %d, %d years old.',
    dateMissing = 'Fill in the day, the month and the year of birth.',
    monthWrong = 'The month goes from 1 to 12.',
    dayWrong = '%s %d has only %d days.',
    months = { 'January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September',
        'October', 'November', 'December' },
    missing = 'Choose a role first.',
    checking = 'Checking...',
    tryAgain = 'That did not work. Please try again.',
    pickTitle = 'Choose your role',
    pickHint = 'This character has no role yet.',
    pickSubmit = 'Choose this role',
    pickCancel = 'Later',
    later = 'You can choose your role at any time with /role.',
    picked = 'You are now a %s.',
    kit = 'Starting items received: %s.',
    kitFull = 'You have no room for: %s. Drop or use something, then type /role to receive it.',
    kitFailed = 'Not received because of a server problem: %s. Type /role to try again.',
    yourRole = 'You are a %s. Only a moderator can reset a role.',
    wasReset = 'A moderator reset your role. You can choose again.',
}

-- The year the game takes place in, shown next to the date of birth.
Config.currentYear = 2077

-- Menu sounds of the game. false = silent.
Config.sounds = { hover = 'ui_menu_hover', press = 'ui_menu_onpress' }

function Config.roleOf(id)
    if type(id) ~= 'string' then return nil end
    for _, role in ipairs(Config.roles) do
        if role.id == id then return role end
    end
    return nil
end
