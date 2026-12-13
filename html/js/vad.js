// VOICE ACTIVATION: the microphone opens by itself while the player speaks, instead of while they hold the talk key
// (each player's own choice, client/main.lua). This listens to the microphone and says when speaking starts and stops:
//   vad {on}     to the game, at each edge. The game decides (dead players do not talk) and opens the microphone
//                the way a key does (voice.js setTalk), so the HUD light, the mouth and the listeners all follow.
// The game tells it set({ on, sensitivity }) through voice.js; voice.js hands it the microphone (use).
//
// It listens to a copy of the microphone: the one sent is muted while closed, and a muted track is silent.

'use strict';

window.VoiceVad = (() => {
    const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'whip_voice';
    const post = (name, data) => fetch('https://' + RES + '/' + name, {
        method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(data || {}),
    }).catch(() => {});

    const TICK_MS = 20;        // how often the level is read
    const HOLD_MS = 450;       // the microphone stays open this long after the last loud moment: between words
    const KEEP_DB = 6;         // once open, a sound this much quieter than the opening level keeps it open
    // Sensitivity 0-100 as the level that opens the microphone: 0 needs a raised voice (-20 dB), 100 opens on almost
    // anything (-70 dB), 50 on a normal voice close to a headset microphone (-45 dB).
    const levelFor = (s) => -20 - 0.5 * Math.max(0, Math.min(100, Number(s)));

    let wanted = false;        // the player talks by voice
    let openAt = levelFor(50); // dB that opens the microphone
    let track = null;          // our copy of the microphone
    let source = null, analyser = null, sink = null, buf = null, timer = null;
    let open = false;          // speaking now, as last said to the game
    let lastLoud = 0;
    let level = -Infinity;     // the last level read, in dB (for the headless tests)

    function say(on) {
        if (on === open) return;
        open = on;
        post('vad', { on });
    }

    function stop() {
        if (timer) { clearInterval(timer); timer = null; }
        if (source) { try { source.disconnect(); } catch (_) { /* gone */ } }
        if (sink) { try { sink.disconnect(); } catch (_) { /* gone */ } }
        source = analyser = sink = buf = null;
        level = -Infinity;
        say(false);
    }

    function tick() {
        analyser.getFloatTimeDomainData(buf);
        let sum = 0;
        for (let i = 0; i < buf.length; i++) sum += buf[i] * buf[i];
        level = 10 * Math.log10(sum / buf.length + 1e-12);
        const now = performance.now();
        if (level >= (open ? openAt - KEEP_DB : openAt)) {
            lastLoud = now;
            say(true);
        } else if (open && now - lastLoud > HOLD_MS) {
            say(false);
        }
    }

    /** Listening only while it is wanted and there is a microphone. */
    function apply() {
        if (!wanted || !track || track.readyState !== 'live') { stop(); return; }
        if (timer) return;
        const c = VoiceAudio.context();
        source = c.createMediaStreamSource(new MediaStream([track]));
        analyser = c.createAnalyser();
        analyser.fftSize = 1024;               // about 21 ms of sound at 48 kHz: one read
        buf = new Float32Array(analyser.fftSize);
        // Wired to a silent output, so the browser keeps feeding it.
        sink = c.createGain();
        sink.gain.value = 0;
        source.connect(analyser);
        analyser.connect(sink);
        sink.connect(c.destination);
        timer = setInterval(tick, TICK_MS);
    }

    /** The game's word: talking by voice or not, and how easily it opens. */
    function set(m) {
        m = m || {};
        wanted = m.on === true;
        if (m.sensitivity !== undefined && Number.isFinite(Number(m.sensitivity))) openAt = levelFor(m.sensitivity);
        apply();
    }

    /** The microphone now (a MediaStreamTrack), or null when there is none. Our copy of the old one stops first: the
     *  browser answers a new ask for the microphone with the old one while any copy of it still runs (voice.js swapMic). */
    function use(t) {
        stop();
        if (track) { track.stop(); track = null; }
        if (t) track = t.clone();
        apply();
    }

    return { set, use, isOpen: () => open, level: () => level };
})();
