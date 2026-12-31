"""Offline test of o77_spawn: pip install lupa, then python -m unittest discover -s tests"""
import unittest
from pathlib import Path

from lupa import lua54  # the platform runs Lua 5.4

SERVER = Path(__file__).resolve().parent.parent / "resources" / "o77" / "o77_spawn" / "server"
CLIENT = SERVER.parent / "client"

# A tiny stand-in for the platform: one player (7), a readiness gate, timers and life phases.
HOST = """
phase, ready, handlers, timers, respawns = "alive", true, {}, {}, 0
creators, threads, ready_events, sent = 0, {}, {}, {}
looks, created, schema = false, false, true
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function Wait() coroutine.yield() end
function tick(n) for _ = 1, n or 1 do for _, co in ipairs(threads) do
    if coroutine.status(co) ~= "dead" then assert(coroutine.resume(co)) end
end end end
exports = {
    open77_appearance = { character = function() return { userId = "u", characterKey = "default" } end },
    open77_creator = {
        expectPlacement = function(_, on) expecting = on; return true end,
        playerPlaced = function(_, id) assert(id == 7); creators = creators + 1; return true end,
        open = function(_, id) reopened = (reopened or 0) + 1; return true end,
    },
}
setmetatable(exports, { __call = function(_, name, fn) exported = exported or {}; exported[name] = fn end })
function RegisterCommand(name, fn) commands = commands or {}; commands[name] = fn end
function TriggerEvent(name, id, isNew) assert(name == "o77_spawn:characterReady"); table.insert(ready_events, tostring(isNew)) end
function TriggerClientEvent(name, id, arg) assert(id == 7); table.insert(sent, name) end
function stage() return exported.characterStage(7) end
function print() end
function RegisterNetEvent(name, fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name], fn) end
AddEventHandler = RegisterNetEvent
function SetTimeout(ms, fn) timers[#timers + 1] = fn end
function runTimers() local due = timers; timers = {}; for _, fn in ipairs(due) do fn() end end
function fire(name, ...) source = 7; for _, fn in ipairs(handlers[name]) do fn(...) end end
Open77 = {
    chat = { send = function() end },
    database = {
        query = { await = function(sql) if sql:find("^INSERT") then created = true end; return {} end },
        single = { await = function(sql)
            if sql:find("open77_creator_looks") then return looks and { found = 1 } or nil end
            return created and { found = 1 } or nil
        end },
    },
    ready = { isReady = function() return ready end },
    players = {
        getLifeState = function() return phase and { phase = phase, bucket = 3 } or nil end,
        kill = function() phase = "dead"; return true end,
        respawn = function(_, options)
            if phase ~= "dead" then return false, "invalid_state" end
            phase, respawns, last = "alive", respawns + 1, options
            return true
        end,
    },
}
"""


class SpawnTest(unittest.TestCase):
    def setUp(self):
        self.lua = lua54.LuaRuntime()
        self.lua.execute(HOST)
        for name in ("config.lua", "creator.lua", "main.lua"):
            self.lua.execute((SERVER / name).read_text(encoding="utf-8"))

    def run_lua(self, code):
        self.lua.execute(code)
        return self.lua.globals().respawns

    def test_new_player_is_placed_once_in_their_own_bucket(self):
        self.run_lua('fire("open77:session:gameplayReady")')
        self.assertEqual(self.run_lua('fire("open77:session:gameplayReady")'), 1)
        self.assertEqual(self.lua.eval("last.bucket"), 3)
        self.assertAlmostEqual(self.lua.eval("last.position.x"), -1191.30)

    def test_waits_for_the_readiness_gate(self):
        self.assertEqual(self.run_lua('ready = false; fire("open77:session:gameplayReady")'), 0)
        self.assertEqual(self.run_lua('ready = true; fire("onPlayerReady", "7", "")'), 1)

    def test_returning_player_keeps_their_saved_position(self):
        for first, second in (('fire("onPlayerReady", "7", "playerstate:restored")',
                               'fire("open77:session:gameplayReady")'),
                              ('ready = false; fire("open77:session:gameplayReady")',
                               'ready = true; fire("onPlayerReady", "7", "playerstate:restored")')):
            self.setUp()
            self.run_lua(first)
            self.assertEqual(self.run_lua(second), 0)

    def test_retries_while_the_player_is_loading(self):
        self.assertEqual(self.run_lua('phase = "respawnpending"; fire("open77:session:gameplayReady")'), 0)
        self.assertEqual(self.run_lua('phase = "alive"; runTimers()'), 1)

    def test_respawns_after_a_death(self):
        self.assertEqual(self.run_lua('phase = "dead"; fire("onPlayerLifeStateChanged", "7", 1, "dead")'), 0)
        self.assertEqual(self.run_lua("runTimers()"), 1)

    def test_leaves_a_player_somebody_else_revived(self):
        self.run_lua('phase = "dead"; fire("onPlayerLifeStateChanged", "7", 1, "dead")')
        self.assertEqual(self.run_lua('phase = "alive"; runTimers()'), 0)

    def test_rejoining_places_the_player_again(self):
        self.run_lua('fire("open77:session:gameplayReady"); fire("onPlayerDisconnected", "7")')
        self.assertEqual(self.run_lua('fire("open77:session:gameplayReady")'), 2)

    def creators(self, code):
        self.lua.execute(code)
        return self.lua.globals().creators

    def test_creator_is_told_to_wait_for_us(self):
        self.lua.execute("tick()")
        self.assertTrue(self.lua.globals().expecting)

    def test_creator_opens_after_placement(self):
        self.assertEqual(self.creators('fire("open77:session:gameplayReady")'), 1)

    def test_creator_opens_for_a_player_at_their_saved_position(self):
        self.creators('fire("onPlayerReady", "7", "playerstate:restored")')
        self.assertEqual(self.creators('fire("open77:session:gameplayReady")'), 1)

    # Looks, then clothes, then ready.
    JOIN = 'fire("open77:session:gameplayReady"); tick(3)'

    def state(self, code):
        self.lua.execute(code)
        return self.lua.eval("stage()"), self.lua.eval("table.concat(ready_events, ',')")

    def test_new_character_goes_through_looks_then_clothes(self):
        self.assertEqual(self.state(self.JOIN), ("looks", ""))
        self.assertEqual(self.state('looks = true; fire("o77_spawn:looksSaved"); tick(3)'), ("clothes", ""))
        self.assertIn("open77:wardrobe_ui:open", self.lua.eval("table.concat(sent, ',')"))
        self.assertEqual(self.state('fire("o77_spawn:wardrobe", true); tick(30)'), ("clothes", ""))
        self.assertEqual(self.state('fire("o77_spawn:wardrobe", false); tick(3)'), ("ready", "true"))
        self.assertTrue(self.lua.globals().created)

    def test_a_look_that_was_not_saved_does_not_count(self):
        self.assertEqual(self.state(self.JOIN + '; fire("o77_spawn:looksSaved"); tick(3)'), ("looks", ""))

    def test_wardrobe_closing_early_does_not_skip_looks(self):
        code = '; fire("o77_spawn:wardrobe", true); fire("o77_spawn:wardrobe", false); tick(3)'
        self.assertEqual(self.state(self.JOIN + code), ("looks", ""))

    def test_a_wardrobe_that_never_opens_does_not_block(self):
        self.assertEqual(self.state("looks = true; " + self.JOIN), ("clothes", ""))
        self.assertEqual(self.state("tick(20)"), ("ready", "true"))

    def test_returning_character_is_ready_and_not_new(self):
        self.assertEqual(self.state("looks, created = true, true; " + self.JOIN + "; tick(20)"), ("ready", "false"))

    def test_leaving_stops_the_sequence(self):
        self.state("looks = true; " + self.JOIN + '; fire("onPlayerDisconnected", "7"); sent = {}; tick(20)')
        self.assertEqual(self.lua.eval("#sent"), 0)
        self.assertEqual(self.lua.eval("#ready_events"), 0)

    def test_stuck_creator_is_closed_and_reopened(self):
        self.state(self.JOIN + '; sent = {}; fire("o77_spawn:creatorStuck", "rp_phone", 1); fire("o77_spawn:creatorRetry")')
        self.assertEqual(self.lua.eval("sent[1]"), "open77_creator:saved")
        self.assertEqual(self.lua.globals().reopened, 1)
        self.assertEqual(self.lua.eval("stage()"), "looks")


# The player's side: time moves half a second per step, and the "server" closes and reopens at once.
CLIENT_HOST = """
now, holder, handlers, threads, sent, honour = 0, nil, {}, {}, {}, true
function GetGameTimer() return now end
function Wait() coroutine.yield() end
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function AddEventHandler(name, fn) handlers[name] = fn end
RegisterNetEvent = AddEventHandler
function show(on) handlers["open77_creator:visibility"](on) end
function TriggerServerEvent(name, a, b)
    sent[#sent + 1] = name:gsub("o77_spawn:", "") .. (name:find("Stuck") and "(" .. tostring(a) .. ")" or "")
    if name == "o77_spawn:creatorStuck" and honour then show(false) end
    if name == "o77_spawn:creatorRetry" then show(true); if mouse_on_retry then holder = "open77_creator" end end
end
Open77 = { cursor = { isCaptured = function() return holder ~= nil, holder end }, input = {} }
function run(seconds) for _ = 1, seconds * 2 do
    now = now + 500
    for _, co in ipairs(threads) do if coroutine.status(co) ~= "dead" then assert(coroutine.resume(co)) end end
end end
function log() return table.concat(sent, " ") end
"""


class CreatorGuardTest(unittest.TestCase):
    def setUp(self):
        self.lua = lua54.LuaRuntime()
        self.lua.execute(CLIENT_HOST)
        self.lua.execute((CLIENT / "creator.lua").read_text(encoding="utf-8"))

    def sent(self, code):
        self.lua.execute(code)
        return self.lua.eval("log()")

    def test_working_creator_is_left_alone(self):
        self.assertEqual(self.sent('show(true); holder = "open77_creator"; run(120)'), "")

    def test_switching_windows_does_not_close_it(self):
        self.assertEqual(self.sent('show(true); holder = "open77_creator"; run(5); holder = nil; run(300)'), "")

    def test_creator_without_the_mouse_is_reopened_when_it_is_free(self):
        self.assertEqual(self.sent('holder = "rp_phone"; show(true); run(10)'), "creatorStuck(rp_phone)")
        self.assertEqual(self.sent('mouse_on_retry = true; holder = nil; run(60)'), "creatorStuck(rp_phone) creatorRetry")

    def test_gives_up_after_three_openings(self):
        log = self.sent("show(true); run(120)").split()
        self.assertEqual(log.count("creatorStuck(nobody)"), 3)
        self.assertEqual(log.count("creatorRetry"), 2)
        self.assertEqual(log[-1], "creatorGaveUp")

    def test_gives_up_when_the_other_page_never_lets_go(self):
        self.assertEqual(self.sent('holder = "x"; show(true); run(120)'), "creatorStuck(x) creatorGaveUp")

    def test_does_nothing_when_the_client_cannot_tell(self):
        self.assertEqual(self.sent("Open77.cursor = nil; Open77.input.isCaptured = function() return true end; show(true); run(60)"), "")

    def test_older_client_still_notices_that_nobody_has_it(self):
        self.assertIn("creatorStuck(nobody)", self.sent(
            "Open77.cursor = nil; Open77.input.isCaptured = function() return false end; show(true); run(10)"))


if __name__ == "__main__":
    unittest.main()
