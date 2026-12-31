"""Offline test of o77_spawn: pip install lupa, then python -m unittest discover -s tests"""
import unittest
from pathlib import Path

from lupa import lua54  # the platform runs Lua 5.4

SERVER = Path(__file__).resolve().parent.parent / "resources" / "o77" / "o77_spawn" / "server"

# A tiny stand-in for the platform: one player (7), a readiness gate, timers and life phases.
HOST = """
phase, ready, handlers, timers, respawns = "alive", true, {}, {}, 0
citizen, creators, threads = true, 0, {}
function CreateThread(fn) threads[#threads + 1] = coroutine.create(fn) end
function Wait() coroutine.yield() end
function tick() for _, co in ipairs(threads) do
    if coroutine.status(co) ~= "dead" then assert(coroutine.resume(co)) end
end end
exports = {
    rp_identity = { isRegistered = function() return citizen end },
    open77_creator = {
        expectPlacement = function(_, on) expecting = on; return true end,
        playerPlaced = function(_, id) assert(id == 7); creators = creators + 1; return true end,
    },
}
function print() end
function RegisterNetEvent(name, fn) handlers[name] = handlers[name] or {}; table.insert(handlers[name], fn) end
AddEventHandler = RegisterNetEvent
function SetTimeout(ms, fn) timers[#timers + 1] = fn end
function runTimers() local due = timers; timers = {}; for _, fn in ipairs(due) do fn() end end
function fire(name, ...) source = 7; for _, fn in ipairs(handlers[name]) do fn(...) end end
Open77 = {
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

    def test_creator_waits_for_the_citizen_form(self):
        self.assertEqual(self.creators('citizen = false; fire("open77:session:gameplayReady"); tick(); tick()'), 0)
        self.assertEqual(self.creators('citizen = true; fire("rp_identity:changed", 7)'), 1)
        self.assertEqual(self.creators('tick(); fire("rp_identity:changed", 7)'), 1)

    def test_creator_opens_when_the_record_loads_late(self):
        self.creators('citizen = false; fire("open77:session:gameplayReady"); tick()')
        self.assertEqual(self.creators("citizen = true; tick()"), 1)

    def test_creator_opens_for_a_player_at_their_saved_position(self):
        self.creators('fire("onPlayerReady", "7", "playerstate:restored")')
        self.assertEqual(self.creators('fire("open77:session:gameplayReady")'), 1)

    def test_creator_opens_without_rp_identity(self):
        self.assertEqual(self.creators('exports.rp_identity = nil; fire("open77:session:gameplayReady")'), 1)


if __name__ == "__main__":
    unittest.main()
