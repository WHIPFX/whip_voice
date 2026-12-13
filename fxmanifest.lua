fx_version 'cerulean'
game 'gta5'

name 'whip_voice'
author 'Whippy'
description 'Voice chat on a voice server of its own: voices placed in 3D, and voice effects'
version '1.1.1'
whip_updates 'WHIPFX/whip_voice'   -- whip_core checks this repository's releases for a newer version

-- voices travel through a voice server (LiveKit); this FiveM server only decides who hears whom
-- the voice server is the built-in one (server/builtin.js), which needs the voice ports open,
-- or your own, set by whip_voice_url in server.cfg
-- bin\       the built-in voice server's downloads
-- service\   opening the voice ports, and the voice bot

shared_script '@whip_core/lib/satellite.lua'
shared_script 'config.lua'
shared_script 'shared/sound_blocks.lua'   -- the building blocks of a sound recipe, and their limits

server_scripts {
    'server/builtin.lua',       -- the built-in voice server's status and relay
    'server/builtin.js',        -- runs the built-in voice server (LiveKit) and the voice bot
    'server/token.lua',         -- voice server tokens and voice identities
    'server/voice_server.lua',  -- the voice server's room API
    'server/players.lua',       -- who is connected to voice
    'server/audibility.lua',    -- the who-hears-whom rule
    'server/hearing.lua',       -- applying the rule four times a second
    'server/lines.lua',         -- voice lines: players who hear each other anywhere (radio frequencies, calls)
    'server/lines_api.lua',     -- voice line exports for other resources
    'server/bots.lua',          -- voice bots: a recording played into a line
    'server/items.lua',         -- the megaphone, radio and speaker items
    'server/megaphone.lua',     -- the megaphone: 3x the range, a bullhorn sound
    'server/radio.lua',         -- the radio: frequencies, and who is on which
    'server/speakers.lua',      -- the speaker: put down anywhere (a car too), a song played from it
    'server/check.lua',         -- /voicecheck: is voice set up right, seen from the game
    'server/main.lua',
}

client_scripts {
    'client/acoustics.lua',     -- how a voice travels
    'client/ways.lua',          -- the way a voice goes round outdoors
    'client/environment.lua',   -- reading the world: rooms, doorways, doors, cars, water
    'client/main.lua',
    'client/megaphone.lua',     -- the megaphone item and its emote
    'client/radio.lua',         -- the radio item: on/off and frequency, the talk emote
    'client/walkie.lua',        -- the radio item's 3D radio on the screen
    'client/speakers.lua',      -- the speaker item: putting it down, its prompt
    'client/debug.lua',         -- /voicedebug
}

-- the page that carries the voices and shows the 3D radio
ui_page 'html/index.html'

-- only this resource's page may call its NUI callbacks
nui_callback_strict_mode 'true'

-- every file the page loads must be listed here
files {
    'html/index.html',
    'html/js/audio.js',
    'html/js/fx.js',            -- the sound engine: recipes built from blocks
    'html/js/lines.js',         -- voices on a line (a radio frequency, a call)
    'html/js/radio.js',
    'html/js/relay.js',         -- the built-in voice server's signalling, through the game
    'html/js/vad.js',           -- voice activation: hears the player speaking
    'html/js/voice.js',
    'html/js/walkie.js',
    'html/js/vendor/livekit-client.umd.js',
    -- its licence and notices: keep them with it
    'html/js/vendor/livekit-client.LICENSE.txt',
    'html/js/vendor/livekit-client.NOTICE.txt',
    -- the 3D radio, and three.js, which draws it
    'html/radio3d/radio.js',
    'html/radio3d/lcd.js',
    'html/radio3d/radio.glb',
    'html/radio3d/lib/build/three.module.min.js',
    'html/radio3d/lib/LICENSE',     -- three.js's licence
    'html/radio3d/lib/examples/jsm/controls/OrbitControls.js',
    'html/radio3d/lib/examples/jsm/environments/RoomEnvironment.js',
    'html/radio3d/lib/examples/jsm/loaders/GLTFLoader.js',
    'html/radio3d/lib/examples/jsm/utils/BufferGeometryUtils.js',
    'html/img/items/*.webp',    -- the items' inventory pictures
    'html/img/items/*.png',
}

-- stream/prop_megaphone_01.ydr: the megaphone in the hand, in place of GTA's own everywhere

dependency 'whip_core'
whip_requires '1.0'   -- the whip_core it is built for: the setup report flags an older one

lua54 'yes'
