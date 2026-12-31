SpawnConfig = {
    -- Kabuki Market Centre, Watson: the hub the roleplay pack is laid out around.
    point = { x = -1191.30, y = 2006.88, z = 7.82 },
    heading = 0.0,

    health = 1.0,
    graceMs = 5000,

    -- Pause between a death and the respawn. rp_trauma then holds the player down where they fell.
    respawnDelayMs = 4000,

    -- Retry while a joining player is still loading.
    joinRetryMs = 250,
    joinTimeoutMs = 30000,

    -- open77_playerstate opens the readiness gate with this note after it has put a returning
    -- player back at their saved position. Those players are left where they are.
    placedNote = "playerstate:restored",

    -- After the looks are saved the wardrobe is opened, again and again until it accepts: it refuses
    -- while the new body is still being dressed.
    wardrobeRetryMs = 4000,
    wardrobeTries = 10,
}
