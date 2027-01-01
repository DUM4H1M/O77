Config = {}

-- The tabs, in order. Never rename an id used below. `empty` = shown when the tab holds nothing.
Config.categories = {
    { id = 'all', label = 'All', icon = 'grid', empty = 'Your pockets are empty.' },
    { id = 'weapons', label = 'Weapons', icon = 'gun', empty = 'You carry no weapons.' },
    { id = 'consumables', label = 'Consumables', icon = 'cup', empty = 'You carry nothing to eat, drink or heal with.' },
    { id = 'cyberdeck', label = 'Cyberdeck', icon = 'deck', empty = 'You carry no cyberdeck.' },
    { id = 'cyberware', label = 'Cyberware', icon = 'chip', empty = 'You carry no cyberware.' },
    { id = 'wardrobe', label = 'Wardrobe', icon = 'shirt', empty = 'You carry no clothes.' },
    { id = 'misc', label = 'Miscellaneous', icon = 'box', empty = 'Nothing else in your pockets.' },
}

-- Where an item goes: its id here, else the start of its id, else what it is (a weapon -> weapons, something
-- you can use -> consumables), else miscellaneous.
Config.items = {
    role_cyberdeck = 'cyberdeck',
}
Config.prefixes = {
    { 'weapon_', 'weapons' }, { 'ammo_', 'weapons' }, { 'cyberdeck_', 'cyberdeck' }, { 'cyberware_', 'cyberware' },
    { 'clothes_', 'wardrobe' }, { 'clothing_', 'wardrobe' },
}

-- The drawing of an item (client/main.lua ICONS) when it is not the one of its tab.
Config.icons = {
    ammo_handgun = 'ammo', ammo_rifle = 'ammo', ammo_shotgun = 'ammo', weapon_katana = 'blade',
    bandage = 'medical', medkit = 'medical', bread = 'food', sandwich = 'food', noodles = 'food',
    id_card = 'card', role_presspass = 'card', role_contacts = 'card', role_toolkit = 'tool', role_roadkit = 'tool',
    role_camera = 'camera', role_scanner = 'medical',
}

-- Items on the ground.
Config.ground = {
    key = 'E',          -- picks up the nearest one (rebindable in the key settings)
    distance = 2.0,     -- metres
    keepMinutes = 60,   -- then it is gone. They are also gone when the server restarts.
    max = 400,          -- on the whole server at once
    -- The object shown for each tab (a name from the prop catalogue of Open//77), or `default`.
    models = { weapons = 'military.case', cyberdeck = 'container.toolbox', default = 'crate.cardboard' },
}

-- Menu sounds of the game. false = silent.
Config.sounds = { hover = 'ui_menu_hover', press = 'ui_menu_onpress' }

Config.text = {
    title = 'Inventory', carried = '%s / %s', slots = '%d / %d slots', cash = 'Cash', giveCash = 'Give cash',
    equipped = 'Equipped', rounds = '%d rounds', weight = 'Weight', quantity = 'Quantity',
    pick = 'Click an item to see what you can do with it.',
    hints = 'Double-click: equip     Drag outside: drop on the ground     Esc: close',
    outside = 'Release to drop on the ground',
    use = 'Use', equip = 'Equip', unequip = 'Unequip', give = 'Give', show = 'Show', inspect = 'Inspect',
    ground = 'Drop', drop = 'Destroy', all = 'All', ok = 'OK', cancel = 'Cancel',
    notEquip = 'This item cannot be equipped.',
    destroy = 'Destroy %s? This cannot be undone.',
    who = 'To whom?', nobody = 'Nobody close enough.', person = 'Person [%d]', searching = 'Looking around...',
    howMany = 'How many?', howMuch = 'How much? You carry %s.', badAmount = 'Enter a number from 1 to %s.',
    noCash = 'You carry no cash.', noDetails = 'Nothing more to see.', details = 'Details',
    dropped = 'You dropped %s.', pickUp = 'Pick up %s', pickUpKey = 'Pick up item', pickedUp = 'You picked up %s.',
    tooHeavy = 'Too heavy to carry.', noRoom = 'No room left in your pockets.', notNow = 'You cannot pick that up now.',
    meta = { name = 'Name', citizenId = 'Citizen ID', birthdate = 'Date of birth', serial = 'Serial number',
        ammo = 'Magazine', equipped = 'Weapon slot' },
}

-- def: what the inventory knows of the item ({ weapon, usable }), or nil.
function Config.categoryOf(item, def)
    if Config.items[item] then return Config.items[item] end
    for _, row in ipairs(Config.prefixes) do
        if item:sub(1, #row[1]) == row[1] then return row[2] end
    end
    if def and def.weapon then return 'weapons' end
    if def and def.usable then return 'consumables' end
    return 'misc'
end
