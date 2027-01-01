"""The inventory screen and the ground items, played against the real opx_inventory code.

pip install lupa, then python -m unittest discover -s tests. It downloads opx_inventory at the commit in
opx/sources.json and applies opx/patches.json, as the setup does. Skipped without a network. The game, the
other resources and the drawing are stand-ins.
"""
import json
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

from lupa import lua54

OPX = Path(__file__).resolve().parent.parent / "opx"
OURS = OPX / "resources" / "o77_inventory"

# Only text crosses between Python and Lua: nothing is shared between two resources, as on the platform.
HOST = r"""
local function write(v)
    if type(v) == 'table' then
        local out = {}
        if #v > 0 then
            for i, x in ipairs(v) do out[i] = write(x) end
            return '[' .. table.concat(out, ',') .. ']'
        end
        for k, x in pairs(v) do out[#out + 1] = ('"%s":%s'):format(k, write(x)) end
        return '{' .. table.concat(out, ',') .. '}'
    elseif type(v) == 'string' then
        return '"' .. v:gsub('[%c"\\]', function(c) return ('\\u%04x'):format(c:byte()) end) .. '"'
    end
    return v == nil and 'null' or tostring(v)
end
local pipe = python_host
host = setmetatable({}, { __index = function(_, name)
    return function(...)
        local out = {}
        for i = 1, select('#', ...) do out[i] = write((select(i, ...))) end
        return load('return ' .. pipe(name, '[' .. table.concat(out, ',') .. ']'))()
    end
end })
function receive(name, text)
    local out = table.pack(_G[name](load('return ' .. text)()))
    for i = 1, out.n do out[i] = write(out[i]) end
    return '[' .. table.concat(out, ',', 1, out.n) .. ']'
end
handlers, api, threads, timers, sentUi, uiHandlers, keys = {}, {}, {}, {}, {}, {}, {}
resource, side, invoking = ..., select(2, ...), nil
function print() end
function GetCurrentResourceName() return resource end
function GetGameTimer() return host.now() end
function GetResourceState() return 'running' end
function GetInvokingResource() return invoking end
function GetInvokingResourceGeneration() return 1 end
function Wait(ms) coroutine.yield(ms or 0) end
function CreateThread(fn) threads[#threads + 1] = { co = coroutine.create(fn), at = 0 } end
function SetTimeout(ms, fn) threads[#threads + 1] = { co = coroutine.create(fn), at = host.now() + ms }; return threads[#threads] end
function ClearTimeout(t) t.dead = true end
function step()
    for _, t in ipairs({ table.unpack(threads) }) do
        if not t.dead and host.now() >= t.at then
            local ok, ms = coroutine.resume(t.co)
            if not ok then error(debug.traceback(t.co, ms), 0) end
            if coroutine.status(t.co) == 'dead' then t.dead = true else t.at = host.now() + ms end
        end
    end
    local left = {}
    for _, t in ipairs(threads) do if not t.dead then left[#left + 1] = t end end
    threads = left
end
function AddEventHandler(name, fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name], fn) end
RegisterNetEvent = function(name, fn) if fn then AddEventHandler(name, fn) end end
function TriggerEvent(name, ...) host.localEvent(name, ...) end
function TriggerServerEvent(name, ...) host.toServer(name, ...) end
function TriggerClientEvent(name, target, ...) host.toClient(name, target, ...) end
function RegisterCommand() end
function RegisterKeyMapping(id, _, _, fn) keys[id] = fn; return true end
function press(name) keys[name]() end
function fire(name, src, ...) source = src; for _, fn in ipairs(handlers[name] or {}) do fn(...) end end
function invoke(caller, name, ...)
    local before = invoking; invoking = caller
    local out = table.pack(pcall(assert(api[name], 'no export ' .. name), ...))
    invoking = before
    if not out[1] then error(out[2], 0) end
    return table.unpack(out, 2, out.n)
end
exports = setmetatable({}, { __call = function(_, name, fn) api[name] = fn; return true end })
local function id(...) return ... end
json = { encode = write }
local function weapons(op) return function(src) return host.weapon(src, op) end end
Open77 = {
    json = json, time = { unix = function() return 1000 end }, log = {}, http = {},
    resource = { generation = function() return 1 end, readFile = function(path) return host.file(path) end },
    exports = {
        callSync = function(...) return host.export(...) end,
        call = function(...) local out = table.pack(pcall(host.export, ...))
            if not out[1] then return nil, out[2] end
            return { await = function() return table.unpack(out, 2, out.n) end, status = function() return 'resolved' end } end,
    },
    sfx = { play2d = id }, hud = { notify = id },
    input = { setActionBlocked = function() return true end, keyFor = function(i) return i == 'opx_inventory.open' and 'I' or 'E' end },
    players = {
        get = function(src) return { position = host.position(src) } end, position = function(src) return host.position(src) end,
        positions = function() return host.positions() end, isDead = function(src) return host.dead(src) end,
        nearby = function(src) return host.nearby(src) end,
    },
    props = { create = function(def) return host.prop(def) end, remove = function(p) return host.unprop(p) end },
    weapons = { assign = weapons('assign'), setAmmo = weapons('setAmmo'), remove = weapons('remove'), clear = weapons('clear'),
        requestSnapshot = weapons('requestSnapshot') },
    database = {},
    ui = { create = function()
        local doc = { shown = false, text_ = {}, rml_ = {}, class_ = {}, value_ = {} }
        function doc:on(kind, sel, fn) uiHandlers[#uiHandlers + 1] = { kind = kind, sel = fn and sel or nil, fn = fn or sel } end
        function doc:onEvent() end
        function doc:text(s, v) assert(type(v) == 'string', s); self.text_[s] = v end
        function doc:rml(s, v) assert(type(v) == 'string', s); self.rml_[s] = v end
        function doc:class(s, c, on) self.class_[s .. '.' .. c] = on ~= false end
        function doc:style() end
        function doc:value(s, v) self.value_[s] = v end
        function doc:show() self.shown = true end
        function doc:hide() self.shown = false end
        function doc:focus() return true end
        function doc:rect() return { x = 280, y = 140, width = 1360, height = 800 } end
        for _, n in ipairs({ 'blur', 'watch', 'unwatch', 'focusElement', 'scrollTo' }) do doc[n] = id end
        screen = doc
        return doc
    end },
}
function ui(kind, sel, e)
    for _, h in ipairs(uiHandlers) do if h.kind == kind and h.sel == sel then h.fn(e or {}) end end
end
local loaded = {}
function require(name)
    if name:sub(1, 1) == '@' then return { open = function(o) wheel = o; return { isOpen = function() return false end } end, closeAll = id } end
    if loaded[name] == nil then loaded[name] = load(host.file(name:gsub('%.', '/') .. '.lua'), '@' .. name)() end
    return loaded[name]
end
"""

# The database: every container starts empty and every write works.
STORE = """
Store = { ready = true, cache = {} }
function Store.Start(fn) end
function Store.MarkDirty() end
function Store.FlushAll() end
function Store.Release() end
function Store.Acquire(id, fn) fn({ id = id, stacks = {}, instances = {} }) end
"""


def lua_text(value):
    """A Python value as Lua source."""
    if isinstance(value, dict):
        return "{" + ",".join(f"[{lua_text(k)}]={lua_text(v)}" for k, v in value.items()) + "}"
    if isinstance(value, (list, tuple)):
        return "{" + ",".join(map(lua_text, value)) + "}"
    if isinstance(value, str):
        return '"' + "".join(f"\\{b:03d}" for b in value.encode()) + '"'
    if value is None or isinstance(value, bool):
        return {None: "nil", True: "true", False: "false"}[value]
    return repr(value)


class World:
    """One server and the full client of player 1. Player 2 only records what it is sent."""

    def __init__(self, root):
        self.root, self.time, self.vms, self.queue, self.running = root, 0, {}, [], []
        self.pos = {1: dict(x=0.0, y=0.0, z=5.0, bucket=0), 2: dict(x=50.0, y=0.0, z=5.0, bucket=0)}
        self.down, self.props, self.notices, self.sent2, self.requests = set(), {}, [], [], 0
        self.ammo = None  # what the game reports for the weapon in hand
        for side in ("server", "client"):
            for name in ("opx_inventory", "o77_inventory"):
                self.load(side, name)
        for name in ("opx_inventory", "o77_inventory"):
            self.call("server", name, "fire", "onResourceStart", None, name)
        weapon = {"label": "Unity pistol", "weightG": 1300, "weapon": "Items.Unity", "unique": True, "ammo": "ammo_handgun"}
        for item, d in {"weapon_unity": weapon, "ammo_handgun": {"label": "Handgun ammo", "weightG": 10},
                        "water": {"label": {"en": "Water", "fr": "Eau"}, "weightG": 500, "usable": True},
                        "role_cyberdeck": {"label": "Portable cyberdeck", "weightG": 900}}.items():
            assert self.export("opx_weapons", "server", "opx_inventory", "RegisterItem", item, d)[0] is True
        for src in (1, 2):
            self.all("server", "opx:playerLoaded", None, [src, {"citizenId": f"CID{src}", "firstname": "A", "lastname": "B"}])
        self.run(6000)

    def load(self, side, name):
        lua = lua54.LuaRuntime(register_eval=False)
        self.vms[side, name] = lua
        host = dict(
            now=lambda: self.time, file=lambda path: (self.root / name / path).read_text(encoding="utf-8"),
            localEvent=lambda n, *a: self.queue.append(("local", side, n, a)),
            toServer=lambda n, *a: self.queue.append(("server", 1, n, a)),
            toClient=lambda n, t, *a: self.queue.append(("client", t, n, a)),
            position=self.pos.get, positions=lambda: self.pos, dead=lambda src: src in self.down,
            nearby=lambda src: [{"playerId": p, "distance": abs(v["x"] - self.pos[src]["x"])}
                                for p, v in self.pos.items() if p != src and abs(v["x"] - self.pos[src]["x"]) < 3],
            prop=self.prop, unprop=lambda p: self.props.pop(p, None) is not None, weapon=self.weapon)

        def pipe(what, text):
            args = json.loads(text)
            try:
                if what == "export":
                    return ",".join(map(lua_text, self.export(name, side, *args))) or "nil"
                return lua_text(host[what](*args))
            except Exception as problem:  # the platform raises in the caller
                return f"error({lua_text(repr(problem))}, 0)"

        lua.globals().python_host = pipe
        lua.execute(HOST, name, side)
        folder = self.root / name
        files = ["config.lua"]
        if name == "opx_inventory" and side == "server":
            files += [f"server/{f}.lua" for f in ("util", "storage", "inventory", "weapons", "stash", "catalogue", "actions", "main")]
        else:
            files += [f"{side}/main.lua"]
        for file in files:
            code = (folder / file).read_text(encoding="utf-8")
            if file == "server/storage.lua":  # no database
                code = STORE
            if name == "opx_inventory" and file == "server/main.lua":
                code = "Inv.RegisterCommands = function() end\n" + code
            lua.execute(code)

    def call(self, side, name, function, *args):
        """Calls a global function of a resource."""
        assert (side, name) not in self.running, f"{name} is called while it waits for an answer"
        self.running.append((side, name))
        try:
            return json.loads(self.vms[side, name].globals().receive(function, ",".join(map(lua_text, args)) or "nil"))
        finally:
            self.running.pop()

    def all(self, side, event, source, args):
        for s, name in list(self.vms):
            if s == side:
                self.call(s, name, "fire", event, source, *args)

    def export(self, caller, side, target, name, *args):
        if target == "opx_core":
            if name == "Notify":
                self.notices.append(args[0])
            accounts = {"money": 750}
            return [{"GetProvider": {"inventory": "opx_inventory", "hud": "hud"}.get(args[0] if args else None),
                     "GetPlayerData": {"accounts": accounts}, "GetPlayer": {"citizenId": "CID"}, "GetMetadata": True,
                     "IsPlayerLoaded": True, "FormatMoney": f"{args[0] if args else 0} E", "GetLocale": "en"}.get(name, True)]
        if target == "hud":
            self.help = args[0] if name == "ShowHelp" else None
            return [True]
        return self.call(side, target, "invoke", caller, name, *args)

    def prop(self, definition):
        self.props[f"p{len(self.props) + self.time}"] = definition
        return list(self.props)[-1]

    def weapon(self, src, op):
        self.requests += 1
        result = [{"slot": 1, "active": True, "ammo": self.ammo}] if op == "requestSnapshot" and self.ammo else {"capacity": 10}
        self.queue.append(("weapon", src, self.requests, [op, True, None, result]))
        return self.requests

    def run(self, ms=1000):
        for _ in range(ms // 50):
            self.time += 50
            for side, name in list(self.vms):
                self.call(side, name, "step")
            queue, self.queue = self.queue, []
            for side, who, event, args in queue:
                if side == "weapon":
                    self.all("server", "open77:weapons:completed", None, [who, event, *args])
                elif side == "local":
                    self.all(who, event, None, args)
                elif side == "client" and who == 2:
                    self.sent2.append((event, list(args)))
                else:
                    self.all(side, event, who, args)

    # What a player does -------------------------------------------------------------------------
    @property
    def screen(self):
        return self.vms["client", "o77_inventory"].globals().screen

    def key(self, resource, name):
        self.call("client", resource, "press", name)
        self.run()

    def ui(self, kind, sel=None, **event):
        self.call("client", "o77_inventory", "ui", kind, sel, event)
        self.run()

    def tiles(self):
        import re
        return re.findall(r'class="tile-name">([^<]*)<', self.screen["rml_"]["#grid"])

    def tile(self, name):
        return f"tile{self.tiles().index(name) + 1}"

    def add(self, item, count=1, src=1):
        assert self.export("x", "server", "opx_inventory", "AddItem", src, item, count)[0] is True
        self.run()

    def held(self, src=1):
        rows = self.export("x", "server", "opx_inventory", "GetItems", src)[0]
        return {r["item"]: (r["count"], r.get("meta") or {}) for r in rows or []}

    def drag(self, name, x, y):
        self.ui("mousedown", ".tile", id=self.tile(name), button=0, mouse_x=400, mouse_y=400)
        self.ui("mousemove", None, mouse_x=420, mouse_y=420)
        self.ui("mousemove", None, mouse_x=x, mouse_y=y)
        self.ui("mouseup", None, mouse_x=x, mouse_y=y)


class InventoryTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.root = Path(tempfile.mkdtemp())
        cls.addClassCleanup(shutil.rmtree, cls.root, True)
        sources = json.loads((OPX / "sources.json").read_text(encoding="utf-8"))
        folder = cls.root / "opx_inventory"
        done = subprocess.run(["git", "clone", "-q", sources["repositories"] + "opx_inventory", str(folder)], capture_output=True)
        if done.returncode:
            raise unittest.SkipTest("opx_inventory could not be downloaded")
        subprocess.run(["git", "-C", str(folder), "checkout", "-q", sources["commits"]["opx_inventory"]], check=True)
        for patch in json.loads((OPX / "patches.json").read_text(encoding="utf-8")):
            if patch["file"].startswith("opx_inventory/"):
                file = cls.root / patch["file"]
                text = file.read_text(encoding="utf-8")
                assert text.count(patch["find"]) == 1, patch["why"]
                file.write_text(text.replace(patch["find"], patch["replace"]), encoding="utf-8")
        shutil.copytree(OURS, cls.root / "o77_inventory")

    def setUp(self):
        self.w = World(self.root)
        for item, count in (("water", 5), ("weapon_unity", 1), ("ammo_handgun", 30), ("role_cyberdeck", 1)):
            self.w.add(item, count)
        self.w.key("opx_inventory", "opx_inventory.open")

    def tearDown(self):
        # Nothing here may open the old wheel behind the screen.
        self.assertIsNone(self.w.vms["client", "opx_inventory"].globals().wheel)

    def test_categories_and_closing(self):
        w = self.w
        self.assertTrue(w.screen["shown"])
        self.assertEqual(w.tiles(), ["Handgun ammo", "Unity pistol", "Water", "Portable cyberdeck"])
        for tab, names in ((2, ["Handgun ammo", "Unity pistol"]), (3, ["Water"]), (4, ["Portable cyberdeck"]), (5, [])):
            w.ui("click", ".tab", id=f"tab{tab}")
            self.assertEqual(w.tiles(), names)
        w.ui("keydown", None, key="i")
        self.assertFalse(w.screen["shown"])
        w.key("opx_inventory", "opx_inventory.open")
        self.assertTrue(w.screen["shown"])
        w.key("opx_inventory", "opx_inventory.open")
        self.assertFalse(w.screen["shown"])

    def test_same_options_as_before(self):
        import re
        w = self.w
        for name, actions in (("Water", "use give inspect ground drop"), ("Unity pistol", "equip give inspect ground drop")):
            w.ui("click", ".tile", id=w.tile(name))
            self.assertEqual(" ".join(re.findall(r'id="act-(\w+)"', w.screen["rml_"]["#actions"])), actions)

    def test_double_click_equips_and_puts_away(self):
        w = self.w
        w.ui("dblclick", ".tile", id=w.tile("Unity pistol"))
        self.assertEqual(w.held()["weapon_unity"][1]["equipped"], 1)
        self.assertIn("tile-worn", w.screen["rml_"]["#grid"])
        w.ui("dblclick", ".tile", id=w.tile("Unity pistol"))
        self.assertFalse(w.held()["weapon_unity"][1]["equipped"])

    def test_drag_out_drops_and_another_player_picks_up(self):
        w = self.w
        w.drag("Water", 600, 500)  # still inside: nothing happens
        self.assertEqual(w.held()["water"][0], 5)
        w.drag("Water", 50, 500)   # outside: how many?
        self.assertEqual(w.screen["text_"]["#ask-title"], "How many?")
        w.ui("change", "#amount", value="3")
        w.ui("click", "#ask-ok")
        self.assertEqual(w.held()["water"][0], 2)
        self.assertEqual(len(w.props), 1)
        self.assertEqual(w.help, "Pick up 3 x Water")
        # Player 2 is too far away, then walks up to it. Player 1 is too late.
        pick = lambda src: w.call("server", "o77_inventory", "fire", "o77_inventory:pickup", src, 1)
        pick(2)
        self.assertNotIn("water", w.held(2))
        w.pos[2]["x"] = 1.0
        w.run()
        self.assertIn(("o77_inventory:near", [1, "water", 3]), w.sent2)
        w.pos[2]["bucket"] = 9  # another instance of the world
        pick(2)
        self.assertNotIn("water", w.held(2))
        w.pos[2]["bucket"] = 0
        w.run()
        pick(2)
        pick(1)
        self.assertEqual((w.held(2)["water"][0], w.held()["water"][0], w.props), (3, 2, {}))
        w.run()
        self.assertIsNone(w.help)

    def test_an_equipped_weapon_keeps_its_serial_and_loses_the_shots_fired(self):
        w = self.w
        w.ui("dblclick", ".tile", id=w.tile("Unity pistol"))
        serial = w.held()["weapon_unity"][1]["serial"]
        w.ammo = {"reserve": 20, "magazine": 4, "capacity": 10}  # ten loaded, six fired
        w.drag("Unity pistol", 1800, 500)
        self.assertNotIn("weapon_unity", w.held())
        self.assertEqual(w.held()["ammo_handgun"][0], 20)
        w.key("o77_inventory", "o77_inventory.pickup")
        self.assertNotIn("weapon_unity", w.held())  # the screen is open
        w.ui("keydown", None, key="escape")
        w.key("o77_inventory", "o77_inventory.pickup")
        meta = w.held()["weapon_unity"][1]
        self.assertEqual((meta["serial"], meta["ammo"], meta["equipped"]), (serial, 4, False))

    def test_refusals_lose_nothing(self):
        w = self.w
        w.ui("click", ".tile", id=w.tile("Portable cyberdeck"))
        w.down.add(1)
        w.ui("click", ".act", id="act-ground")
        self.assertIn("role_cyberdeck", w.held())
        w.down.clear()
        w.ui("click", ".act", id="act-ground")
        self.assertNotIn("role_cyberdeck", w.held())
        w.add("water", 51)  # almost nothing else fits
        w.ui("keydown", None, key="escape")
        w.key("o77_inventory", "o77_inventory.pickup")
        self.assertIn("Too heavy to carry.", w.notices)
        self.assertEqual(len(w.props), 1)

    def test_give_and_destroy(self):
        w = self.w
        w.ui("click", ".tile", id=w.tile("Water"))
        w.ui("click", ".act", id="act-give")
        self.assertIn("Nobody close enough.", w.screen["rml_"]["#ask-body"])
        w.ui("click", "#ask-cancel")
        w.pos[2]["x"] = 1.0
        w.ui("click", ".act", id="act-give")
        w.ui("click", ".choice", id="person2")
        w.ui("click", ".small", id="step1")
        w.ui("click", "#ask-ok")
        self.assertEqual((w.held()["water"][0], w.held(2)["water"][0]), (3, 2))
        w.ui("click", ".act", id="act-drop")
        w.ui("click", ".small", id="stepall")
        w.ui("click", "#ask-ok")
        self.assertEqual(w.held()["water"][0], 3)  # asks again before destroying
        w.ui("click", "#ask-ok")
        self.assertNotIn("water", w.held())
        self.assertEqual(w.props, {})


if __name__ == "__main__":
    unittest.main()
