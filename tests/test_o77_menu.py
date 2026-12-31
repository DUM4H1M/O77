"""Offline test of the character menu: what it shows for a given rp_hud snapshot."""
import unittest
from pathlib import Path

from lupa import lua54

MENU = Path(__file__).resolve().parent.parent / "resources" / "o77" / "o77_menu" / "client" / "main.lua"

HOST = """
handlers, commands, shown, captured = {}, {}, nil, false
function print() end
function Wait() end
function CreateThread(fn) fn() end
function GetCurrentResourceName() return "o77_menu" end
function RegisterNetEvent(name, fn) handlers[name] = fn end
AddEventHandler = RegisterNetEvent
function RegisterCommand(name, fn) commands[name] = fn end
function RegisterKeyMapping(_, _, k, fn) key, press = k, fn; return true end
function TriggerServerEvent() end
Open77 = { hud = { notify = function(text) shown = text end }, input = { isCaptured = function() return captured end },
    exports = { call = function(_, name, a)
        if name == "context" then
            local lines = { a.title }
            for _, row in ipairs(a.options) do lines[#lines + 1] = row.label end
            shown = table.concat(lines, " | ")
        end
        return { await = function() return true end }
    end } }
function open(state) shown = nil; if state then handlers["rp_hud:state"](state) end; press(); return shown end
"""


class MenuTest(unittest.TestCase):
    def setUp(self):
        self.lua = lua54.LuaRuntime()
        self.lua.execute(HOST)
        self.lua.execute(MENU.read_text(encoding="utf-8"))
        self.lua.execute('handlers["onClientResourceStart"]("o77_menu")')

    def test_shows_name_money_and_job(self):
        self.assertEqual(self.lua.eval(
            'open({ id = 3, rpName = "Vandrix", cash = 0, account = 1234567, wallet = { state = "ok" },'
            ' job = { label = "Mechanic", onDuty = true } })'),
            "Vandrix | Cash: 0 €$ | Bank account: 1 234 567 €$ | Job: Mechanic (on duty) | Player ID: 3")

    def test_unknown_money_is_never_shown_as_zero(self):
        self.assertIn("Cash: unavailable", self.lua.eval('open({ id = 3, wallet = { state = "store_unavailable" } })'))
        self.assertIn("Cash: loading", self.lua.eval('open({ id = 3, wallet = { state = "not_loaded" } })'))

    def test_never_opens_over_another_screen(self):
        self.assertIsNone(self.lua.eval("(function() captured = true; return open({ id = 3 }) end)()"))

    def test_opens_again_after_closing(self):
        self.lua.eval("open({ id = 3 })")
        self.assertIn("Player ID: 3", self.lua.eval("open()"))


if __name__ == "__main__":
    unittest.main()
