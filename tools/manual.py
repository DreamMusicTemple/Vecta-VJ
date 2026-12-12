#!/usr/bin/env python3
"""The Vektur VJ user guide — one source for every build.

  python3 tools/manual.py

Writes
  web/vecta-vj.html                         (between MANUAL markers: const MANUAL = [...])
  native/Shared/Model/Manual.generated.swift (UserGuide.sections)
  docs/USER_GUIDE.md                        (the same guide as a document)

Content model: a list of chapters; each chapter is (title, summary, blocks). Blocks:
  ("h", text)          sub-heading        ("p", text)      paragraph
  ("list", [items])    bullet list        ("code", text)   code example
  ("table", [rows])    first row = header
Inline: **bold** and `code`.
"""
import json, os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

M = []
def ch(title, summary, *blocks): M.append({"title": title, "summary": summary, "blocks": list(blocks)})
H = lambda t: ("h", t)
P = lambda t: ("p", t)
L = lambda *items: ("list", list(items))
C = lambda t: ("code", t.strip("\n"))
T = lambda *rows: ("table", [list(r) for r in rows])

# ------------------------------------------------------------------------------------------------ 1
ch("Welcome to Vektur VJ", "What the app is for and what it can do.",
   P("Vektur VJ is a live visual instrument for iPad by **Dream Music Temple**, with factory presets by **DMT Cymatics**. "
     "You build a set of moving visuals — generators, video, camera, text and your own code — arrange them in a grid of "
     "scenes and layers, and play them live in time with music. Everything can react to sound: the bass, mids, highs, the beat, "
     "the pitch of a voice, or modifiers you design yourself."),
   H("What you can do"),
   L("Mix up to 16 layers × 32 scenes of clips with blend modes, opacity and an A/B crossfader.",
     "Play scenes in order with the master **▶ Scenes** button, each scene lasting a set number of bars, and loop sections.",
     "Load a song: Vektur VJ detects its tempo and downbeat, shows it on a timeline and keeps the scenes in sync with it.",
     "Use 152 generators (cymatics, sacred geometry, 3D, tunnels, landscapes, space, nature, op-art, audio scopes, illustrated icons and Maya & Aztec art) and 99 effects and processors, including 360° and fulldome (planetarium) tools.",
     "Play the **Cybernetic & Alien** families: wireframe and chrome faces, the Alien Intelligence family, UFOs and spacecraft, alien worlds and 1980s vector geometry, with sci-fi effects to match.",
     "Play **Vektur Spectra**, the built-in synth: everything you play drives the visuals.",
     "Program **Vektur Pulse**, the 16-track drum machine with colour-coded lanes, a paintable step grid and eight chainable patterns — and play the same 16 sounds on **MPC pads** with samples, slicing, GENERATE and three touch strips.",
     "Play the **Maya & Aztec** family: a carved sun-stone calendar, rain-god and codex masks, a stepped pyramid and temple friezes, in 2D and 3D.",
     "Play the **illustrated icon** families — Nature & Animals, Robots & Mechs, Retro Future & Studio, Ancient Egypt and Aztec Icons — each drawing in six styles (cartoon, illustrated, wireframe, neon, gold, woodcut), alone or as a sticker sheet.",
     "Load SVG vector files and animate their strokes along their paths, or use them as masks.",
     "Map the output onto a stage with **Advanced Output**: polygon slices made straight from an SVG drawing of the stage.",
     "Write text and lyrics in 25 futuristic fonts — or import your own — with glow, outlines and animations.",
     "Live-code your own sources and effects in GLSL (Shadertoy style) or ISF, and import shaders from Drambo, isf.video and VDMX.",
     "Design audio-reactive modifiers from scratch: envelope followers, beat envelopes, synced LFOs, step sequencers, pitch and expressions.",
     "Route sources and effects through node patches with mixes and feedback loops.",
     "Control everything from MIDI, OSC, a hardware keyboard, macros and AUv3 host automation."),
   H("Two ways to run it"),
   T(["Build", "What it is", "Audio comes from"],
     ["iPad app", "The full app, full-screen, with external display output", "Demo beat, microphone/interface, audio file, a song on the timeline, or the AUv3 bridge"],
     ["AUv3 plug-in", "The same app inside AUM, Loopy Pro, Cubasis, Logic Pro for iPad or any AUv3 host", "The host track — including other AUv3 instruments and effects"]),
   P("Sets (compositions), banks and shaders are shared between the app and the plug-in."))

# ------------------------------------------------------------------------------------------------ what's new
ch("What's new", "The latest additions to the synth, the drum machine and Settings.",
   H("Three synths with sequences, the perform lane and video export"),
   L("**Three synths**: pick **1 2 3** at the top of the Synth panel. Each has its own sound, presets, MIDI channel (1 all, 2 and 3 by default) and sequence; the keyboard plays the selected one.",
     "**Glide keyboard**: slide a finger along the keys to play every note it reaches; several fingers play chords.",
     "**Sequences** (Synth → **Sequence**): 8 patterns of 1 to 8 bars per synth, with their own lengths and chain (independent of the drum patterns; the transport starts them together), recorded from the keyboard or a MIDI keyboard (**● REC**, snapped to a grid or as played) and edited on a piano roll — tap to add or remove, drag to move, drag the right edge to lengthen. Patterns chain like the drum machine's, transpose, quantise and copy.",
     "**Faster, safer start**: the logo shows the moment you tap the icon and stays (with a spinner) while the engine, audio and your set load. If a start ever fails, the next one opens safely with an empty set and offers to restore yours.",
     "**Smoother with panels open**: floating windows, knobs and strips no longer use blurred shadows (which the iPad re-rendered on every frame over the moving output), controls no longer redraw when a clip or scene changes, and when the visuals are too heavy for the iPad they render a little smaller until there is room again (recording and export always use the full size).",
     "**One transport**: PLAY on the drum machine or in a sequence starts the drums and every synth's sequence together on the next beat.",
     "**Effects per pattern**: a synth pattern can bring its own chorus, phaser, delay and reverb (set them, then **Capture**); the synth's own come back after it.",
     "**Perform lane** (Drums → FX): paint the touch strips' levels and the punch-ins (Pulsate, Warp, Fish-eye, Explode, Strobe, Freeze, Reverse, Blackout) on the 1/16 steps of each drum pattern.",
     "**Perform channel** (Settings → MIDI, default 16): MIDI notes 36–43 hold the punch-ins and 44–46 play the touch strips — from a keyboard, a DAW track, or a **Vektur VJ Send** that receives MIDI.",
     "**Export video** (the film button next to ● REC): the set rendered offline — every frame drawn and encoded at full quality, up to 4K at 60 fps — with the track and the synths and drums as its soundtrack.",
     "**Recording in the plug-in** places each picture at the moment its sound is heard (the host renders sound ahead of time), so picture and sound line up in the file.",
     "**Clip menu** (hold a clip): now a scrolling popover — **Attach to a drum pad…** adds the clip to that pad's clips, **Attach to a synth…** makes it launch on that synth's notes, and **Move or swap…** then tap the destination slot.",
     "**Clip triggers** (hold a clip → Clip triggers…, or the MPC page): every pad and synth that launches clips on one screen — which clip, how it plays, **length** (until replaced, 4 / 2 / 1 bars, ½ bar, 1/4, 1/8, 1/16), every Nth hit, chance, softest hit, **after N launches** go to a scene / next / random scene / stop, **choke groups** (pads use their drum choke group) and a **punch-in** held while the clip plays.",
     "**64 synth presets** (twice as many), including a drum & bass set — neuro, reese, talking, jump-up and FM growl basses.",
     "**GENERATE: Drum & bass**: neuro, reese, talking (\"yoy\") and jump-up basses, FM growls, a resampled monster bass, a clean DnB sub, DnB kick, snare crack and neuro stabs — FM and detuned sources, noise fur, mid-focused diode drive, tempo-synced talking motion, a second resampling stage and a mono sub below 110 Hz.",
     "**Smoother sliders**: a moving slider sends its value straight to the sound engine and updates the rest of the interface less often, which keeps sound and picture steady while you play."),
   H("MPC pads and a 16-track drum machine"),
   L("**16 tracks**: Vektur Pulse grows from 6 to 16 tracks, each a drum model or a sample. Older sets open with their 6 tracks unchanged.",
     "**MPC page** (Drums → MPC): 16 pads with a sample editor — start / end, one shot / loop / ping-pong / hold, ADSR, tune, fine, pan, reverse, mute groups, normalise, crop.",
     "**Sample library** with banks (folders) shared by the app and the plug-in; import files or whole folders.",
     "**Detect hits** in a drum break, move / add / delete the markers, and **slice** it onto the pads.",
     "**GENERATE** from Vektur Vortex: describe a sound (or pick one of 53 types) and it is made on the iPad and put on a pad.",
     "**Touch strips**: three strips below the pads play stutter, delay, reverb, filter, pitch, gate and bit crush — and move any visual parameter (Touch strip 1–3 in the ~ menu).",
     "**Pads launch clips**: launch, one-shot, hold, random or next clip of a layer. **Record** pad hits into patterns, **MIDI in** to the pads and **MIDI out** of pads and steps.",
     "**Bluetooth MIDI** in Settings: connect Bluetooth keyboards and pad controllers, or make the iPad a Bluetooth MIDI device.",
     "**Floating drum and synth windows**: move them anywhere and resize them from the bottom-right corner; they open larger.",
     "**Clips on pads**: drag up to 16 clips onto each pad and choose how a hit picks one (in order, random, shuffle, by velocity, all at once) and how it plays (launch, one shot, hold).",
     "**FISH-EYE** and **EXPLODE**: two new hold pads next to PULSATE and WARP.",
     "The bottom row of cards now reaches the bottom of the screen, giving the clip grid a little more room."),
   H("Interface"),
   L("**Welcome screen and guided tour**: a four-step tour builds a set with Starfield, Polygon Tunnel, Spirograph and a Text layer, showing how to change shapes, add LFO modulation and style text. Skip it at any point; **Don't show this at start-up** (or Settings → Welcome & guided tour) decides whether it appears when the app opens. Your own set is kept and offered back at the end.",
     "**Dice** (bottom of the left rail): randomise Sources, Effects, Synth presets, Drum presets or Patch nodes on all layers or the layers you pick. Each die can be rolled again and again; **Undo last roll** goes back one roll.",
     "**Zoom** (below the dice): 100 %, 75 % or 50 %. At 50 % the interface shows twice the width and height of controls. A small window (a plug-in window, Split View, Stage Manager) zooms out on its own so no control is cut off.",
     "**About**: tap the DMT CYMATICS logo at the top left for contact details, the website and the privacy policy.",
     "**Generate** (top of Sources): build a shape, landscape or face source from a few choices — see the Generate chapter.",
     "**Full-screen output**: tap the picture to show a large **X** in the middle; tap it to close the output.",
     "**Four LFOs** (Audio React → LFOs): each with 14 shapes — including one you **draw** with your finger — a cycle from 1/16 to 8 bars, and **Plays**: once, twice, 4 times or loop. Pick LFO 1–4 from any **~** button.",
     "**Motion paths**: touch and hold a clip → **Motion path…** and draw the lines and curves its picture travels along, one trip every 1 beat to 32 bars, in time with the tempo.",
     "**● REC in the plug-in**: record the Output picture with the sound of the DAW channel Vektur VJ sits on, straight from inside your host.",
     "**Photos**: Sources → **Photo or video from Photos…**, or touch and hold a slot → **Photo or video from Photos…**, opens Apple's photo picker. Videos (Photos keeps them as .mov) come in as they are, so even long clips import quickly; HEIC photos are converted to JPEG. Vektur VJ only receives the item you choose and needs no Photos permission.",
     "**Performance panel**: tap the fps readout on the Output monitor for frame rate, slowest frame, GPU time, CPU use, memory and heat. Orange means that value is under strain. Tap again to close; it costs nothing while closed.",
     "**Faster start-up**: shaders are prepared in the background, so the app opens straight away. Unused layer buffers are released after two seconds, and more is freed when the system is short of memory.",
     "**Mac**: Vektur VJ also runs on Mac computers with Apple silicon, as an iPad app from the Mac App Store.",
     "**Vektur VJ Send**: a companion plug-in for the other channels of your host, so each layer can react to its own channel (Layer tab → **Audio from**). See the AUv3 plug-in chapter.",
     "The **scratch wheel** folds away behind its arrow; **+ Scene** sits above the Layers column; the drum machine has a new layout of its own."),
   H("Vektur Spectra (synth)"),
   L("**Presets**: 32 factory sounds and 16 slots of your own, saved with the set, with export and import of preset files (see the Vektur Spectra chapter).",
     "**A lighter, faster engine**: the synth uses about half the processing it used to, so more voices, unison and effects fit before an older iPad runs out of headroom.",
     "**Tighter timing**: hardware MIDI notes reach the synth without waiting for the screen, and in a plug-in host every note plays on the exact sample the host sent it."),
   H("Vektur Pulse (drum machine)"),
   L("**Presets**: 32 factory kits with their own grooves (house, techno, breaks, hip-hop, trap, drum & bass, dub, electro, afro, dembow, lo-fi, industrial, minimal, downtempo, garage, ritual, disco, synthwave, jungle, footwork, drill, hardstyle, amapiano, Jersey club, baile funk, dubstep, psytrance, trance, IDM, krautrock, gqom, Latin) and 16 slots of your own.",
     "**Per-step effects**: every step has its own **Crush**, **Delay** and **Reverb** dials.",
     "**Chance**: a probability per step, so grooves vary by themselves.",
     "**Samples**: touch and hold a track to import a WAV or FLAC file; the sample's name replaces Kick, Snare… and it is saved in the set.",
     "**Rate** at its top setting is now off at every sample rate (at 96 kHz it used to soften the drums slightly)."),
   H("Everywhere"),
   L("**PANIC!** in the top bar stops every note and sound and restarts the audio engine.",
     "**Import fonts** for text clips (TTF, OTF, WOFF, WOFF2), saved inside the set.",
     "**Settings**: audio engine **Sample rate** and three **Latency** settings, **Battery Saving Mode**, **Don't Sleep Mode**, **Background Audio**, **Enable MIDI Input**, **Enable MIDI Learn**, and a searchable **Parameter & MIDI CC list** you can export.",
     "Audio comes back by itself after a call, Siri or a change of headphones or audio interface."))

# ------------------------------------------------------------------------------------------------ 2
ch("Quick start", "From a blank screen to a moving, beat-synced show in a few minutes.",
   L("Open the app. The first time, it starts with a **blank composition** (after that, your last session comes back as you left it). To explore a ready-made set, open **Files → Load demo set** (left rail). Nothing plays until you choose a sound source.",
     "Pick a sound: **Track…** above the grid to load a song, or Audio React → Input → Microphone or **Demo beat**. The visuals then react to it.",
     "Tap a clip in the grid to play it on its layer. Tap the ■ on a playing clip to stop it. Hold a clip for its menu (Cue, Stop, Copy, Paste, Delete…); **Cue** previews it in the Cue monitor, and **GO** sends it live.",
     "Tap a **scene header** (Scene 1, Scene 2 …) to show that scene: every clip in the column starts, and layers with an empty slot in that column stop, so the output shows exactly that scene.",
     "Tap **▶ Scenes** in the top bar: the scenes now play in order, each for its number of bars. Hold the button to loop.",
     "Open the **Sources** library (left rail), select an empty slot and pick a generator — try **Linescape** or **Neon Ring Tunnel**.",
     "In the inspector at the bottom, tap the **~** beside a parameter until it says LOW: that parameter now follows the bass.",
     "Choose your music under **Audio React → Input**: Microphone, an audio file, or **Track (timeline)** to load a song."),
   P("Tip: double-tap any slider to reset it. Every slider tracks its own finger, so you can move several at once."))

# ------------------------------------------------------------------------------------------------ 3
ch("The interface", "Every area of the screen, from top to bottom.",
   H("Top bar"),
   T(["Control", "What it does"],
     ["☰ (Library)", "Opens or closes the library drawer."],
     ["▶ Scenes / ■ Stop", "Tap ▶ to play the scenes in order; while they play the button turns into **■ Stop**; tap it to stop. Hold: loop on / off. The readout shows scene and bar, e.g. S3 · 2/4 ⟲."],
     ["− 120.0 +", "Tempo in BPM. − / + nudge by 1 BPM."],
     ["TAP", "Tap in time to set the tempo; the beat lands on your last tap."],
     ["SYNC", "Where the tempo comes from: INT (internal), AUDIO (follows the detected beat), MIDI (MIDI clock), HOST (AUv3 host). TRACK shows while a song plays on the timeline."],
     ["● ● ● ●", "Beat dots: the current beat of the bar."],
     ["PANIC!", "Stops every note and sound at once — synth voices, hanging MIDI notes, the drum sequencer, recording, effect tails — and restarts the audio engine with the same input. (In a plug-in host it stops the notes; the host runs the audio.)"],
     ["Level / input", "Audio level meter and the current input. Tap it to open Audio React."],
     ["Display", "External screens and projectors connect automatically; the ⧉ button on the Output monitor opens the floating output window."],
     ["● REC", "Records the output with its sound to a video (see Recording your performance)."],
     ["⚙", "Settings, including this user guide."]),
   H("Track timeline"),
   P("Under the top bar. Load a song with **Track…**; the strip shows its waveform, a bar grid, your scenes as coloured blocks along the song, "
     "the loop region and the playhead. See *Scenes, the sequencer and songs*."),
   H("Left rail and library"),
   T(["Rail button", "Library section"],
     ["Sources", "Generators, Patch (node routing), Text / lyrics and text styles, SVG files, Camera, video or image files, Duplicate / Clear slot."],
     ["Effects", "Every effect and processor, grouped by category. Tapping one adds it to the current target (clip, layer or master)."],
     ["Code", "Code Lab: new sources and effects, templates, imported shaders, ISF examples, your shader library, audio modifiers."],
     ["Banks", "VJ Artist banks (the built-in DMT Cymatics bank and artist packs you import) and your own user banks of clips, video, images, GIFs, audio, shaders and code scripts."],
     ["Presets", "DMT Cymatics presets (four packs; pack 3 is Cybernetic & Alien, pack 4 Maya & Aztec): complete clips with parameters, modulation and effects. Presets marked **GLSL** bring their own Code Lab shader."],
     ["Files", "Import media into a bank, export / import compositions, new empty composition, reload the demo set."]),
   P("On a 13″ iPad in landscape the library docks as a column; on smaller screens it slides over the grid."),
   P("**Find**: the Sources and Effects lists start with a find box. Type part of a name or a category (\"tunnel\", \"3d\", \"fulldome\", \"glitch\"): "
     "only matching items stay, grouped under their headings. Several words must all match. Return (Search on the iPad keyboard) loads the first match; "
     "✕ clears it. What you typed stays there until you clear it, so switching away and back keeps your search."),
   H("Clip grid"),
   P("Scenes run across the top, layers down the side (the highest layer is on top of the picture). Each cell is a slot holding one clip."),
   L("**Tap** a clip: play it on its layer. **Tap** an empty slot: select it and open Sources.",
     "**Stop a single clip**: a playing clip shows a round **■** button in its top-right corner; tap it to stop just that clip. Its layer goes dark and the other layers keep playing. The clip's hold menu also has **■ Stop** directly under **Play**.",
     "**Hold** a slot and let go: its menu. A clip: **Cue** (preview without playing), **Play** (**Play from the start** while it is playing), **■ Stop** right under it (stops just this clip; greyed out when the clip isn't playing), **Copy**, **Cut**, **Paste** over it, **Duplicate** to the next empty slot, **Rename**, **Save to a bank**, **Delete**. An empty slot: **Paste**, **Load a source**, **From a bank**, **Import a file**.",
     "**Hold and drag** a clip onto another slot: on a clip you choose **Replace** (overwrite it), **Swap** (exchange the two) or **Copy here** (keep the original); on an empty slot, **Move** or **Copy**. A playing clip keeps playing in its new slot.",
     "Copy works across layers and scenes, and the clipboard keeps its clip until you copy another, so you can paste it many times.",
     "**Scene header**: tap to show the scene — its clips start and layers that are empty in it stop (or jump to it while ▶ Scenes is playing); hold for the scene sheet (name, length in bars, ▶ Play from here and ■ Stop, loop points, insert / delete).",
     "**+ Scene**: adds a scene, up to 32.",
     "**+ Layer / − Layer**: up to 16 layers."),
   H("Layer strip (right of each row)"),
   T(["Control", "What it does"],
     ["Name", "Selects the layer and opens its Layer tab."],
     ["Opacity slider", "How strongly the layer shows."],
     ["M / S", "Mute / solo."],
     ["Blend", "Normal, Add, Screen, Multiply, Lighten, Darken, Difference, Overlay."],
     ["XF", "Crossfader side: – (both), A or B."],
     ["SEQ", "On: the layer follows ▶ Scenes. Off: you keep manual control of it while the sequence runs."],
     ["■", "Stops whatever clip is playing on the layer (same as the ■ on the playing clip)."]),
   H("Monitors, crossfader and pads"),
   L("**Output**: the live picture, with frame rate. With Advanced Output on it shows the mapped picture with slice outlines (outlines appear on this monitor only).",
     "**Cue**: the selected clip, rendered privately. **GO** sends it live.",
     "**Crossfader**: blends layers set to side A with layers set to side B.",
     "**Master**: overall brightness.",
     "**STROBE** (hold), **FREEZE** (toggle), **REVERSE** (hold), **BLACKOUT** (hold), **PULSATE** (hold: the output zooms in 20% and back out every quarter beat), "
     "**WARP** (hold: the output melts into a random psychedelic warp with chromatic aberration — a different warp on every press), "
     "**FISH-EYE** (hold: the picture bulges through a lens, its edges curving away into the dark) and **EXPLODE** (hold: the picture shatters into tiles that fly outwards and spin, "
     "and snaps back together when you let go — a different burst on every press) — performance pads."),
   H("Inspector"),
   P("The bottom panel. Tabs: **Clip** (the selected clip's source, text style, code, patch and its effects), **Layer** (opacity, blend, "
     "crossfader side, autopilot and layer effects), **Master** (composition, output resolution, macros, master effects) and **Audio React** "
     "(input, analysis meters, every active modulation, your modifiers) and **Advanced Output** (projection mapping slices). Parameters are shown as cards you scroll sideways; **+ Effect** adds to "
     "the current target. **🎲** on a source or effect card randomises its parameters for a quick new look; **↶** puts the previous values back."))

# ------------------------------------------------------------------------------------------------ 4
ch("How a set is organised", "The hierarchy from composition to output, and the order things are drawn.",
   T(["Level", "Holds"],
     ["Composition (set)", "Tempo, scenes, layers, master effects, code shaders, modifiers, macros."],
     ["Scene", "One column of the grid. Has a name and a length in bars."],
     ["Layer", "One row. Opacity, blend mode, crossfader side, SEQ, autopilot, layer effects."],
     ["Clip", "One slot: a source (generator, text, video, image, camera, code source or patch) plus clip effects."],
     ["Effect", "A processor in a chain: clip effects, then layer effects, then master effects."]),
   H("Render order each frame"),
   L("For every playing layer, bottom to top: source → clip effects → layer effects → blended onto the picture so far (blend mode × opacity × crossfader).",
     "The finished picture → master effects → master brightness, strobe and blackout → Output and external display.",
     "The Cue monitor renders the selected clip separately."),
   P("Order matters: an effect on the **clip** only changes that clip; on the **layer** it changes whatever plays on the layer; on the **master** it changes the whole picture."))

# ------------------------------------------------------------------------------------------------ 5
ch("Clips and playback", "Loading, triggering, cueing and moving clips.",
   L("Load: select a slot, then choose from Sources, Presets or Code.",
     "Speed: −4× to 4× in the Source card; negative plays backwards. **Reverse** flips it.",
     "**Scratch**: spin the jog wheel to scrub the clip (videos scrub frames).",
     "**Restart** jumps back to the start (text animations restart too).",
     "Duplicate to next slot / Clear slot: in Sources → Slot.",
     "**Autopilot** (Layer tab): moves the layer to its next clip every 1–8 bars.",
     "**Motion path**: touch and hold a clip → **Motion path…** to make its picture travel (see below).",
     "**From Photos**: touch and hold an empty slot → **Photo or video from Photos…**, or a full one → **Replace with a photo or video from Photos…**. The item plays in that slot.",
     "**Layer speed** (Layer tab) and **Master speed** (Master tab) multiply every clip's own speed: slow a whole layer down for a breakdown, or speed everything up for the drop."),
   P("Videos, images and camera clips have Size, Hue (−1 = original colours) and Pulse (grows on the beat)."),
   H("Motion paths: keyframed movement"),
   P("Touch and hold a clip and choose **Motion path…**. Tap **Add motion** to start from a circle, then shape the path on the stage, which has the shape of the output:"),
   L("**Drag** a point to move it. **Tap** empty space to add a point (it joins the nearest part of the path). **Double-tap** a point to switch it between a smooth **curve** (round) and a sharp **corner** (square), so a path mixes straight lines and curves. **Touch and hold** a point to remove it. Point 1 (the other colour) is where the trip starts.",
     "**One trip takes** 1 beat to 32 bars and follows the tempo, so the movement lands on the beat. It starts when the clip is launched.",
     "**Plays**: **Loop** (round and round), **Back & forth**, or **Once** (stops at the end).",
     "**Closed loop** joins the last point back to the first. **All curves** / **All lines** set every point at once. **Ease in & out** slows the start and end of each trip; **Turn with the path** rotates the picture to face where it is going.",
     "**Picture size** shrinks the picture so it has room to travel (the dashed box shows it at point 1). **Start shape** offers a circle, a figure 8, a zig-zag and a straight left-to-right line.",
     "The picture moves before the clip's effects run, so trails, echoes and feedback follow it. **Remove** takes the motion off; switching **Motion on** off keeps the path for later."),
   P("Motion paths work on every kind of clip — generators, text, videos, images, SVGs and patches — and are saved with the set (and in the plug-in's state inside your DAW project)."),
   H("Clip launch: on the beat, with transitions"),
   P("Master tab → **Clip launch** sets how clips and scenes you tap (or trigger by MIDI, OSC or host automation) start:"),
   T(["Setting", "Choices"],
     ["Start on", "**Now**, **Next beat**, **Next bar** or **Next 4 bars**. A waiting clip blinks with a dashed outline until it starts."],
     ["Transition", "**Cut**, or blend from the layer's previous clip over ½ beat to 2 bars."],
     ["Style", "**Fade**, **Wipe** (a soft edge sweeps across), **Luma** (the bright parts of the new clip arrive first) or **Glitch** (blocks flip over with a sideways shove)."]),
   P("The scene sequencer already changes on its own bar grid, so it is never delayed, but it uses the same transition. Stopping a clip is always immediate."),
   H("Master colour"),
   P("Master tab → **Hue shift** turns every colour around the colour wheel and **Saturation** fades the picture to grey (0) or pushes it (2). "
     "Both work on the final output, can be MIDI-learned and are host-automatable in the plug-in."))

# ------------------------------------------------------------------------------------------------ 6
ch("Scenes, the sequencer and songs", "Playing scenes in time, looping sections, and locking scenes to a song.",
   H("Scene lengths"),
   P("Every scene has a length in bars (1–64 from the chips, any length 1–256 with the stepper). Hold a scene header to change it. "
     "The header shows the length under the name."),
   H("▶ Scenes"),
   L("Tap: starts at the selected scene (or the loop start when looping) and moves to the next scene when its bars are up.",
     "Layers with **SEQ** on switch to the new scene's clip. An empty slot keeps the previous clip playing, so a layer can hold across scenes.",
     "Without a loop, playback stops after the last scene. **Hold** the button to loop: by default the last scene wraps to the first.",
     "While the scenes play, the button shows **■ Stop**; tap it to stop. The clips on screen stay where they are.",
     "Tapping a scene header while playing jumps there in time.",
     "**Hold a scene header** for its sheet: under **▶ Play scenes from here** is **■ Stop**, which stops the scenes (it is greyed out when nothing is playing)."),
   H("Loop points"),
   P("In the scene sheet: **Loop starts here**, **Loop ends here**, **Loop only this scene**, **Loop all**, **Loop off**. Scenes inside the loop "
     "show a bar under their header. Keys: P play/stop, L loop."),
   H("Songs on the timeline"),
   L("**Track…** loads a song — WAV, MP3, FLAC, AIFF or M4A (the app keeps a copy). **MP4 and MOV videos work too: their audio is extracted** and the picture is ignored (load the video into a slot to see it); a video without sound says so. Loading another file replaces it. Tempo and the first downbeat are detected automatically; the confidence shows beside the BPM.",
     "Transport: **▶ / ❚❚** play and pause, **■** stops and rewinds (to the loop start when a section or scene loop is set). In the **⟲** track sheet you can also **Replace** or **Remove** the track.",
     "If the tempo is half or double, use **÷2 / ×2**. If the bar lines are early or late, nudge the downbeat with **◂ / ▸** (⅛ beat).",
     "While the song plays, scenes follow the **song position**: bar 17 of the song is always the same scene.",
     "**Tap** the timeline to jump (snapped to the beat). **Drag** to loop a section (snapped to bars). **Tap a scene block** to loop the track with that scene. **Double-tap** to go back to the whole track.",
     "**Fit scenes** sizes your scenes to cover the song: 8 bars each, longer if the song would need more than 32 scenes. Scenes holding clips are never deleted.",
     "**Song sections → scenes** (⟲ track sheet): **Detect sections** listens for where the song changes — intro, build, drop, break — and makes one scene per section, each exactly as long as its section. Choose **4, 6, 8, 10, 12 or 16 sections** to get exactly that many (10 is a classic split for a full track). Then fill each scene's column with visuals that match that part of the song.",
     "**Scenes follow the track** (⟲ track sheet): scenes start and stop together with the track, so pressing ▶ on the track runs the whole arrangement.",
     "If the song is longer than the scenes: with loop on, the loop range repeats; with loop off, the last scene holds."),
   H("How the track loops (⟲ track sheet)"),
   T(["Mode", "What happens"],
     ["Whole track, then repeat (default)", "The song plays from beginning to end and starts again. Scenes follow the song position."],
     ["Play once", "The song plays to the end and stops."],
     ["Section", "A part you drag on the waveform repeats (snapped to bars)."],
     ["In sync with scenes", "A range of scenes loops, and a section of the track of exactly the same length loops with it. You choose the scenes (from / to) and the **bar where the track section starts**; **Match the scenes' position** puts it where those scenes sit in the song."]),
   H("Example: looping part of a song against two scenes"),
   P("Scene 1 and Scene 2 are 2 bars each, so together they last 4 bars. Open ⟲ → **In sync with scenes**, choose Scenes 1 to 2, then set the track section "
     "to start at **bar 5** (4 bars in). The track now loops from bar 5 to the end of bar 8 — 4 bars in to bar 8 — over and over, while Scene 1 plays for the "
     "first 2 bars of each pass and Scene 2 for the last 2. The scene loop is set to Scenes 1–2 automatically. Choose **Whole track** to go back to "
     "playing the song from beginning to end."),
   P("The scene sheet has shortcuts: **Loop the track with this scene…** and **Loop the track from Scene 1 to here…**."),
   H("In an AUv3 host"),
   P("Set SYNC to HOST and press ▶ Scenes: scenes follow the host's song position, so looping a region in the host loops the matching scenes."))

# ------------------------------------------------------------------------------------------------ 7
GEN_DESC = [
 ("Cymatics & sacred geometry", [
  ("Mandala", "Petal rings that bloom outward. Petals, Rings, Hue, Glow."),
  ("Chladni Plate", "Standing-wave sand patterns from vibrating plates (modes N and M)."),
  ("Flower Lattice", "Overlapping circles in a spinning grid."),
  ("Metatron's Cube", "The 13-circle figure with its connecting lines."),
  ("Yantra", "Nested triangles and lotus rings."),
  ("Hex Pulse", "Hexagon tiles with a wave of light travelling outward on the beat."),
  ("Interference", "Ripples from several moving sources adding and cancelling."),
  ("Spiral", "Logarithmic spiral arms.")]),
 ("Audio scopes", [
  ("Spectrum Bars", "The live spectrum as bars, optionally mirrored."),
  ("Oscilloscope", "The live waveform as a glowing line."),
  ("Polar Spectrum", "The spectrum bent into a circle."),
  ("Beat Rings", "Rings that expand on every beat."),
  ("LED Matrix", "A dot-matrix display lit by the spectrum."),
  ("Lissajous", "Curves from two frequency ratios.")]),
 ("3D", [
  ("3D Orb", "A raymarched sphere with bumps that swell with the bass."),
  ("3D Torus Field", "Infinite field of twisting tori."),
  ("3D Cube Field", "Fly through a grid of rotating cubes."),
  ("Synth Terrain", "Retro wireframe landscape under a striped sun.")]),
 ("Landscapes", [
  ("Linescape", "Horizontal lines over a moving landscape, drawn with hidden-line removal. **Mountain** turns flat sound-wave lines (0) into jagged mountain ranges (1); **Peaks** sharpens the ridges and opens a valley; **Height** scales them; **Audio** pushes the spectrum into the nearest lines; **Grid** adds vertical lines for a wireframe look; **Lines**, **Speed**, **Hue**. Camera: **Cam Height** lifts the camera over the land (low = skimming the ground, high = an aerial view); **Turn** curves the flight path left (−) or right (+) instead of flying straight; **Bank** leans the camera into the turn like a helicopter, with a gentle sway. **Shape** changes the land: 0 mountains, 1 pyramids, 2 buildings (a city of blocks with a street down the middle) — values in between blend the two; with buildings and pyramids, **Peaks** sets how many there are and how tall they get.")]),
 ("Tunnels", [
  ("Tunnel", "The classic twisting tunnel."),
  ("Polygon Tunnel", "A neon tunnel with 3–12 sides (hexagon by default)."),
  ("Wormhole", "Turbulent, bending tunnel of clouds with a bright core."),
  ("Neon Ring Tunnel", "Glowing rings rushing toward you; each ring follows a part of the spectrum."),
  ("Warp Speed", "Hyperspace star streaks."),
  ("Data Tunnel", "A square tunnel of data cells lit by the audio.")]),
 ("Nature & texture", [
  ("Plasma", "Classic flowing plasma."), ("Fire", "Rising flames."), ("Nebula Clouds", "Slow cosmic clouds."),
  ("Water Caustics", "Light patterns at the bottom of a pool."), ("Aurora", "Curtains of northern lights."),
  ("Starfield", "Twinkling stars."), ("Voronoi Cells", "Living cell pattern."), ("Metaballs", "Blobs that merge and split."),
  ("Fractal Zoom", "Endless zoom into the Mandelbrot set."), ("Julia Set", "Morphing Julia fractal."),
  ("Warp Grid", "A chequerboard twisted by the bass."), ("Truchet Flow", "Animated arc tiles.")]),
 ("Sacred geometry II", [
  ("Seed of Life", "The seven-circle seed, growing into the Flower of Life with Rings."),
  ("Golden Spiral", "Sunflower seeds placed at the golden angle; dots swell with the spectrum."),
  ("Rose Curves", "Layered mathematical roses with 2–12 petals."),
  ("Spirograph", "A glowing hypotrochoid trail; Ratio and Offset change the figure."),
  ("Star Polygons", "Nested star figures ({5/2}, {7/3} …) turning at different speeds."),
  ("Sunburst Rays", "Radiating rays with a beat-pulsing core."),
  ("Concentric Squares", "Twisting square rings flowing in or out.")]),
 ("Audio-reactive II", [
  ("Radial Equalizer", "The spectrum as bars around a ring."),
  ("Waveform Ribbons", "Stacked live waveforms as glowing ribbons."),
  ("Pulse Dot Grid", "A grid of dots rippling outward, sized by the spectrum."),
  ("Radar Sweep", "A radar screen with sweep trail, rings and blips."),
  ("Vinyl Spin", "A spinning record whose grooves follow the spectrum."),
  ("Barcode Stripes", "Scrolling barcode lines; heights follow the audio."),
  ("Glitch Bars", "Shifting bars that break up harder on the beat.")]),
 ("3D III: morphing shapes, city and snakes", [
  ("Morph Shapes 3D", "A lit 3D solid that morphs between six shapes: 0 Sphere, 1 Cube, 2 Octahedron, 3 Torus, 4 Cylinder, 5 Blob. Pick **Shape A** and **Shape B** and slide **Morph** to blend straight from one to the other (map Morph to a MIDI fader or an audio modifier). **Auto Morph** above 0 cycles through all six on its own, holding each briefly. **Twist** wrings the shape, **Ripple** adds a moving surface pattern, **Glow** adds a halo, and **Audio** swells it with the bass."),
  ("Morph Swarm 3D", "Fly through an endless field of the same six shapes. Each one spins and morphs at its own pace (**Morph Rate**); **Spacing**, **Size**, **Turn** and **Fog** shape the flight, and **Audio** pumps the shapes with the spectrum."),
  ("Supershape 3D", "A 3D superformula: **Symmetry**, **Pinch** and **Shape** turn it into stars, flowers, rounded cubes or spiky shells. **Morph** animates between forms on its own; set it to 0 to hold a shape."),
  ("City Flight 3D", "Fly down the streets of an endless night city. **Style**: 0 rectangular skyscrapers with lit windows, 1 pyramids with neon bands, 2 a mix of both. **Height** and **Block** set building height and block size; **Cam Height** flies from street level up over the rooftops; **Turn** curves the flight path left and right and **Bank** tilts into the turns like a helicopter. The path is always kept clear, so the camera never flies into a building. **Windows** lights more windows, **Neon** brightens the street grid and pyramid bands, and **Audio** makes the buildings rise with the spectrum."),
  ("Snakes 3D", "3D snakes that move like real snakes: the S-curves travel along the body as it moves forward. **Style**: 0 Slither (snakes crossing a floor, seen from above), 1 Swim (sea serpents in open space), 2 Coil (snakes spiralling up poles), 3 Ouroboros (rings that ripple round and round), 4 Weave (big serpents weaving through space in front of the camera). **Snakes** sets how many (1–6); **Length**, **Thickness**, **Wiggle** (how many curves) and **Swing** (how wide) shape each one. **Skin**: 0 plain, 1 bands, 2 diamond back, 3 scales, 4 **beads** (the body becomes a chain of glowing beads; try Hue 0 and Pattern Hue 0.08 for hot red-orange), 5 **zebra** (black-and-white rings), 6 **zigzag glyphs** (glowing zigzags and dots on a dark body), 7 **neon** (dark body with glowing edges and stripes); **Hue** colours the body and **Pattern Hue** the pattern or glow. **Camera** swings the view round, and **Audio** makes the bodies swell with the music.")]),
 ("Living patterns", [
  ("Kaleido Fractal 3D", "Fly down a tunnel through a folded, crystalline 3D fractal — the classic psytrance look. **Symmetry** sets the mirror segments around the tunnel, **Iterations** the detail, **Fold**, **Twist** and **Scale** the shape; **Hue** and **Spread** colour it; **Audio** swells the folds with the bass and flashes on the kick."),
  ("Hyperbolic Tiling", "An endless sacred-geometry disc: the Poincaré disc tiled with triangles that get smaller forever toward the rim. **P** and **Q** choose the tiling ({5,4}, {7,3}, {8,3}…; impossible pairs are corrected automatically). **Drift** glides through the hyperbolic plane, **Spin** turns it, **Lines**, **Fill** and **Glow** set the look."),
  ("Tentacle Field", "Rows of glowing tentacles rising from below, swaying with suckers and bright tips, in up to 4 layers of depth. **Count**, **Height**, **Sway**, **Speed**, **Thickness**, **Suckers**; **Hue** for the bodies, **Tip Hue** for the glow; **Audio** makes them reach and wave with the music."),
  ("Cell Division", "Living cells that stretch, pinch and split in two, again and again, each with a glowing membrane and nuclei. **Cells** sets how many, **Rate** how often they divide, **Wobble** how alive the membranes look; **Audio** pulses the cells and nuclei."),
  ("Particle Swarm", "Hundreds of GPU particles with light trails, pulled around by the music: the bass widens the swarm (**Bass Pull**), the kick bursts it outward (**Kick Burst**) and the mids swirl it (**Swirl**). **Shape**: 0 rings, 1 figure-eight, 2 tumbling sphere, 3 vortex. **Particles** up to 240, **Size**, **Trails**, **Hue**, **Spread**, **Glow**."),
  ("Reaction-Diffusion", "Living, growing patterns from a chemical simulation (Gray-Scott) that keeps evolving: **Pattern** 0 coral, 1 cells that divide, 2 worms, 3 spots, 4 maze. **Drops** seeds new growth on the beat, **Audio** lets the bass bend the pattern, **Speed** runs the simulation faster, **Scale** sets the size of the forms. **Palette** 0 neon, 1 heat, 2 chrome; **Relief** adds 3D lighting.")]),
 ("Neon glyph worlds II", [
  ("Iso Mosaic", "A symmetrical isometric board of dark raised tiles with light outlines, glowing glyph tiles (stepped crosses, zigzags, chevrons, dot grids), pins topped with glowing balls, target rings and orange sparks, with curved comet tendrils fanning out from the centre. **Mirror** makes it symmetrical; **Scale** sets tile size; **Outlines**, **Glyphs**, **Pins**, **Rings** and **Sparks** set how much of each; **Tendrils** sets how many curves (0 for the board alone); **Hue** and **Spread** set the glyph palette; **Audio** pulses the tiles and bobs the pins."),
  ("Glyph Totem", "A tall, mirror-symmetric column of glyph bands that scrolls upward: zigzags, diamond chains, ring targets, stair steps, chevrons and pins with glowing balls. **Rows**, **Width** and **Detail** shape it; **Accents** adds warm red / yellow rows; **Mirror** off spreads it across the screen."),
  ("Third Eye", "A glowing almond eye with a ringed iris that looks around and blinks, flame lashes, and turning concentric frames. **Blink**, **Look**, **Iris Hue**, **Frame Hue**, **Flames** and **Frames** shape it; **Audio** dilates the pupil and stretches the flames."),
  ("Lantern Arch", "A fan of curved stems rising from one point, each topped with a glowing bulb, with target rings at the base. **Stems**, **Spread**, **Height**, **Curl**, **Bulb**, **Hue** and **Stem Hue** shape it; **Sway** and **Audio** move it."),
  ("Neon Coral", "Branching glowing coral that sways, with bright tips on every branch. **Corals**, **Angle**, **Levels**, **Thickness**, **Hue** and **Tip Hue** shape it; **Depth** puts corals at different distances, softening the far ones."),
  ("Circuit Flight 3D", "Fly over a glowing circuit board: traces with data pulses running along them, pads, rings and raised chips with pins. **Chips**, **Height**, **Traces**, **Pulse**, **Warp** (rolling board) and **Mesh** (grid overlay) shape it; **Colour** 0 neon (Hue), 1 white, 2 hologram rainbow."),
  ("Chrome Flow", "Flowing liquid chrome reflecting a banded studio light. **Warp** sets how much it swirls, **Bands** the reflections, **Tint** colours it, and **Iridescence** turns it into oil-slick rainbows."),
  ("Comet Rain", "Falling streaks of light with bright heads and floating orbs. **Count**, **Speed**, **Length**, **Head**, **Hue** and **Spread** shape it; **Angle** tilts the rain (90 makes it horizontal)."),
  ("Chakana Float 3D", "Fly through space full of floating, turning stepped-cross tiles with glowing outline rings. **Spacing**, **Size**, **Spin**, **Lines**, **Hue**, **Spread** and **Fog** shape it.")]),
 ("Neon glyph worlds", [
  ("Chakana Field 3D", "Glide over a field of neon blocks: stepped crosses with glowing outline rings on top, striped diamond pyramids, flat glyph tiles and lamp pillars with glowing bulbs. **Density** fills the field, **Crosses** sets how many cells are stepped crosses, **Lamps** how many of the rest are lamps. **Lines** sets the number of outline rings, **Hue** and **Spread** the palette (blue → cyan → green by default), **Cam Height** and **View** the camera, and **Audio** lifts the blocks with the spectrum."),
  ("Glyph Carpet", "An endless floor of glowing glyph tiles: diamonds, stepped crosses, chevrons, rings, squares and dot grids. **Tilt** goes from flat top-down (0) to a floor stretching to the horizon (1); **Mirror** makes it symmetrical; **Density**, **Glow**, **Hue**, **Spread** and **Spin** shape the look; **Audio** lights tiles with the spectrum."),
  ("Neon Drips", "Iridescent liquid dripping from the top of the screen, with drops falling off the tips. **Floor** adds puddles rising from the bottom; **Film** sets how many oil-slick colour bands run over the liquid; **Chrome** adds white highlights; **Wobble**, **Length** and **Speed** move the drips; **Audio** swells them with the bass."),
  ("Spirit Lamps", "Rows of glowing teardrop flames on thin stems with floating orbs, in several layers of depth. Layers away from the **Focus** depth go soft, like a camera lens (**Blur**). **Flame**: 0 fire, 1 rainbow, 2 neon in the chosen Hue. **Lamps**, **Layers**, **Size**, **Sway**, **Orbs** and **Stems** shape the scene; **Audio** pulses the flames."),
  ("Wire City 3D", "Fly through a wireframe city over a rolling mesh landscape. **Style**: 0 towers, 1 stepped ziggurats, 2 pyramids, 3 mixed. **Mesh** sets the grid density, **Warp** how much the ground rolls, **Colour** 0 neon (Hue), 1 white, 2 hologram rainbow. **Glitch** slices the picture sideways on the beat; **Turn** curves the flight."),
  ("Serpent Swirl 3D", "Fly down a tunnel lined with glowing stepped-cross glyphs while serpents spiral round you. Uses the same **Skin** options as Snakes 3D (beads by default). **Serpents** (1–6), **Radius**, **Twist**, **Thickness** and **Wobble** shape the swirl; **Glyphs** lights the tunnel wall; **Turn** rolls the view; **Audio** makes the bodies and glyphs pulse.")]),
 ("3D II", [
  ("Gyroid 3D", "Fly through an infinite gyroid lattice."),
  ("Menger Sponge 3D", "A rotating fractal sponge (1–4 levels)."),
  ("Infinite Pillars 3D", "Columns of random heights on an endless floor."),
  ("Checker Floor", "An infinite chequered floor that can turn as you fly."),
  ("Wave Mesh", "A wireframe sea of sine waves and audio."),
  ("Retro Sun", "Synthwave sun with sliced bands over a neon grid.")]),
 ("Space & nature II", [
  ("Spiral Galaxy", "A galaxy with spiral arms, dust and twinkling stars."),
  ("Constellations", "Drifting stars joined by lines."),
  ("Ocean Waves", "A sea to the horizon with sun glitter."),
  ("Sky Clouds", "Drifting clouds; Sunset warms the sky."),
  ("Smoke", "Rising, curling smoke."),
  ("Lava Lamp", "Slow molten blobs with glowing rims."),
  ("Ink Marble", "Swirled marbled ink with fine veins."),
  ("Bubbles", "Rising, wobbling soap bubbles."),
  ("Lightning", "Forked lightning bolts that flash on the beat."),
  ("Plasma Orb", "A plasma ball with crawling arcs.")]),
 ("Patterns & op-art", [
  ("Moiré Circles", "Two ring patterns sliding over each other."),
  ("Hypno Spiral", "A classic hypnotic spiral."),
  ("Kaleido Noise", "Noise folded into a kaleidoscope."),
  ("Flow Field", "Streamlines following a turning noise field."),
  ("Honeycomb Glow", "Hexagon cells pulsing in waves."),
  ("Triangle Mosaic", "Shimmering triangle tiles."),
  ("Circuit Board", "Traces and pads with signals racing along them."),
  ("Neon Rain", "Falling glyph streaks.")]),
]
blocks = [P("A **source** is what a clip shows. Generators are drawn live on the GPU and every parameter can be audio-modulated.")]
for group, items in GEN_DESC:
    blocks.append(H(group))
    blocks.append(T(["Generator", "What it draws"], *items))
blocks += [
 H("Text and lyrics"),
 P("Sources → **Text / lyrics** or one of the **Text styles**. In the Text style card choose one of 25 fonts — System, Chakra Petch, Orbitron, "
   "Audiowide, Exo 2, Rajdhani, Michroma, Oxanium, Tektur, Zen Dots, Russo One, Monoton, Major Mono Display, Share Tech Mono, Red Hat Mono, "
   "Unbounded, Bungee, Bebas Neue, Teko, Righteous, Wallpoet, Megrim, Press Start 2P, VT323 and Silkscreen "
   "(all SIL Open Font License) — and an animation. Typing in the text box never triggers keyboard shortcuts."),
 P("**Your own fonts**: tap **Import font…** at the end of the font list and choose a TTF, OTF, WOFF or WOFF2 file (up to 5 MB; up to 24 per set). "
   "The selected text clip switches to it, and it appears after the built-in fonts with a dashed outline. Imported fonts are saved inside the set, so an exported "
   "set opens with its fonts on another iPad or browser. To remove one, tap its × (in the browser) or touch and hold it (on iPad); text clips that used it go back to "
   "the default font. Only import fonts you are licensed to use and share."),
 T(["Parameter", "What it does"],
   ["Size", "Text size."], ["Hue / Hue 2", "Colour at the top / bottom (−1 = white / same as Hue): a vertical gradient."],
   ["Glow", "Soft neon glow around the letters."], ["Outline", "Outline width; above 0.5 the fill fades out for hollow neon letters."],
   ["Tracking", "Letter spacing."], ["Speed / Amount", "Speed and strength of the animation."], ["Pulse", "Grows and brightens on the beat."]),
 T(["Animation", "Effect"],
   ["Static", "No movement."], ["Wave", "Letters ripple."], ["Glitch", "Slices shift and the colours split on the beat."],
   ["Marquee", "Scrolls sideways continuously."], ["Flicker", "Random neon flicker."], ["Beat zoom", "Punches in on each beat."],
   ["Tilt 3D", "Swings back and forth in perspective."], ["Wipe", "Reveals left to right, then repeats."],
   ["Typewriter", "Types itself out; restarts when triggered."], ["Decode", "Characters scramble then lock in."],
   ["Lyrics", "Shows one line at a time, changing every 1, 2, 4, 8 or 16 beats (Amount). Write one lyric line per row."]),
 H("SVG files: stroke animation and masks"),
 P("Sources → **SVG file…** loads a vector drawing (.svg) — a logo, a line drawing, sacred geometry, a stage plan. Vektur VJ draws its paths itself and "
   "animates the strokes along them; **SVG sample** loads a small geometry drawing to try. The file is kept inside the set, so it travels with exports and banks. "
   "Paths, rectangles (rounded too), circles, ellipses, lines, polylines and polygons are drawn, with their transforms, colours, opacity and fill rule "
   "(from attributes, style=\"\" and simple CSS classes). Gradients, text, embedded images, masks and clip paths in the file are skipped; very detailed files are "
   "trimmed to 24 000 points. Dark colours (black icons) are drawn white so they show on the stage."),
 T(["Animation", "What it does"],
   ["Draw on", "Each path draws itself from start to end over **Cycle** beats, holds, and fades for the next round. **Stagger** spreads the paths out so they draw one after another."],
   ["Travelling dash", "A dash of light runs along every path once per **Cycle**; **Dash** sets its length."],
   ["Pulse", "All paths drawn; the line width kicks at the start of every cycle."],
   ["Static", "No movement; **Reveal** sets how much of every path is drawn."]),
 T(["Parameter", "What it does"],
   ["Cycle", "Length of one animation round in beats (¼ to 32)."], ["Stagger", "Delay between paths, 0 = all together."],
   ["Width", "Line width."], ["Glow", "Neon glow around the lines."], ["Hue", "−1 = the file's own colours; 0…1 tints every line one colour."],
   ["Fill", "Fills closed shapes (in their fill colour, or the stroke colour for outlines)."], ["Dash", "Length of the travelling dash."],
   ["Size / Rotate", "Scale and turn the drawing."], ["Audio", "Lines get thicker with the bass."],
   ["Mask", "0 off · 1 mask: white shapes on black · 2 inverted mask."], ["Feather", "Softens the mask (and the lines)."],
   ["Reveal", "How much of each path is drawn (modulate it for builds)."]),
 P("**Masking**: tap **Use as mask** in the SVG card. The drawing turns white on black, closed shapes fill, and its layer switches to **Multiply** — "
   "so the layers below show only through the shapes. **Invert mask** cuts the shapes out instead. Feather softens the edge; keep the animation running to "
   "reveal a picture stroke by stroke. **Make output slices** turns the drawing's closed shapes into Advanced Output slices."),
 H("Video, images and cameras"),
 P("Sources → Video or image file, or Camera. On iPad, USB capture cards and webcams appear as cameras (iPadOS 17)."),
 H("Patch"),
 P("A clip made of connected nodes — see *Node patches*."),
]
ch("Sources", "Generators, text, media and patches.", *blocks)

ch("Generate: shapes, landscapes and faces", "A quick new way to create a source from a few choices.",
   P("There are several ways to choose or create a source in Vektur VJ: pick one of the generators or generator families in **Sources**, "
     "load a **preset** or a **bank**, add **text**, a **video, image, GIF or SVG file**, a **photo or video from Photos** or a **camera**, route sources and effects through a **node patch**, "
     "write your own in **Code Lab**, or let the **Dice** pick for you. **Generate** offers another, quicker way: choose what you want, set a few "
     "controls and create it in the selected slot."),
   H("Using Generate"),
   L("Open **Sources** in the left rail and tap **Generate** at the top of the list.",
     "Choose **Shapes**, **Landscapes** or **Faces**, then the kind you want.",
     "Set the **Colours** (two hues), the **Look**, the **Motion** and the **Effects**, then tap **Create in selected slot**. The new source plays at once; "
     "create again to replace it, or pick another slot in the grid first. **Surprise me** picks a random type and settings.",
     "Every control stays in the Clip panel afterwards, where it can be driven by an LFO, the audio or MIDI with the **~** button, learned to a MIDI knob, "
     "or put on a macro. The type itself (Shape, Landscape, Face) shows by name there, and can be modulated to step through the shapes."),
   T(["Type", "Choices"],
     ["Shapes", "Polygon, Star, Prism, Pyramid, Cube, Bipyramid, Sphere, Torus, Vecta Ship, Pixel Invader (an original arcade-style pixel alien) and Arcade Cabinet — 2D and 3D, drawn as glowing vector wireframes."],
     ["Landscapes", "Synth Grid (a valley with a road through it), Mountains, Ocean and Canyon, flown over under a striped sun and stars."],
     ["Faces", "Wire Head, Mask, Robot and Alien, drawn with glowing contour lines; robot and alien eyes glow and blink."]),
   H("Controls"),
   T(["Control", "What it does"],
     ["Shape · Landscape · Face", "Which design."],
     ["Sides", "Shapes: the number of sides of the polygon, star, prism, pyramid, bipyramid, sphere and torus (3–12)."],
     ["Geometry · Detail", "Shapes: more rings, deeper points, taller prisms or extra copies. Landscapes: how dense the grid is. Faces: how many contour lines."],
     ["Hue · Hue 2", "The two colours the lines blend between."],
     ["Wireframe", "Line thickness (for the pixel invader, from solid pixels to outlines)."],
     ["Outline", "The glow around the lines (faces: the glow around the silhouette)."],
     ["Warp", "Bends the geometry (landscapes: curves the horizon)."],
     ["Speed", "How fast everything moves: spin, flight, surges."],
     ["Spin X / Y / Z", "Turning speed around each axis (Turn sways the landscape camera)."],
     ["Move X / Y / Z", "Moves the object left–right, up–down and nearer–further (landscapes: strafe and camera height). Put an LFO on them to make it drift."],
     ["Break Apart", "Pulls the pieces away from each other: edges, pixels, terrain tiles or slices of the head."],
     ["Surge", "A power surge: a glow that travels along the lines."],
     ["Sparks", "Sparks thrown off the surge (needs Surge above 0)."],
     ["Audio", "How much the music pulses the size and brightness."],
     ["Expression · Blink", "Faces: how far the mouth opens (it also moves with the music), and how often the eyes blink."],
     ["Sun · Stars · Fog", "Landscapes: the size of the sun, how many stars, how quickly the distance fades."]),
   P("Generate is a starting point: more types will be added to it over time."),
)

ch("Cybernetic & Alien: faces, aliens, UFOs, worlds and vector geometry", "Five generator families and the styles they share.",
   P("Five families sit under their own headings in Sources, after the main Generators list: **Cybernetic Faces**, **Alien Intelligence**, "
     "**UFOs & Spacecraft**, **Alien Worlds** and **Vector Geometry**. They work like every other source: on any layer, with any blend mode, through effect "
     "chains and patches, with every parameter modulatable (~), MIDI-learnable and assignable to macros. Most have a **Variant** parameter that switches between "
     "several designs in one generator, so a single MIDI knob or a macro can step through them live."),
   H("Rendering styles"),
   P("The faces and craft share one set of **Style** numbers (a style a generator can't use falls back to its nearest look):"),
   T(["Style", "Look"],
     ["0 Neon wireframe", "Glowing mesh lines in the Hue colour, with a faint ghost of the surface underneath so the features read."],
     ["1 Monochrome vector", "Grey vector lines, no glow."], ["2 Phosphor green", "Green vector-monitor lines."], ["3 Electric blue", "Blue lines."],
     ["4 Magenta & cyan", "Two-tone lines that shift across the shape."], ["5 White vector", "Pure white lines."],
     ["6 RGB chromatic", "A rainbow that moves across the screen."], ["7 Holographic", "Iridescent lines with scanlines and a rim glow."],
     ["8 Solid shaded", "Lit, shaded geometry (metal for the craft), with a hint of the mesh."], ["9 Point cloud", "Only the mesh points, as dots."],
     ["10 Contour scan", "Faces only: dense horizontal scan contours that follow the head."],
     ["11 Liquid chrome", "Faces only: iridescent mirror chrome."], ["12 Duotone print", "Faces only: orange and blue halftone print."],
     ["13 Skin", "Faces only: soft natural skin shading with pores and glossy eyes."], ["14 Grain", "Faces only: high-contrast black-and-white photo with film grain."]),
   H("Backdrops (faces)"),
   T(["Backdrop", "What appears behind the head"],
     ["0 None", "Black."], ["1 Contour ripples", "Psychedelic ripples that follow the head's outline outward."],
     ["2 Wire floor", "A glowing grid floor running to the horizon."], ["3 Synthwave", "Grid floor, striped sun and horizon glow."],
     ["4 Orbit ring", "A tilted halo ring around the head (it shows chrome in style 11)."]),
   H("Cybernetic Faces"),
   T(["Generator", "What it is and how to play it"],
     ["Wireframe Head", "A human head and shoulders. **Variant**: 0 portrait (gentle sway), 1 turntable (keeps turning at **Spin**), 2 side profile, 3 low-poly (triangulated mesh), 4 digital distortion (glitching slices), 5 living mesh (vertices ripple with the music), 6 fragmenting (the head breaks into blocks and reassembles on a slow beat cycle), 7 hologram (scan band and flicker). **Effect** sets how strong the variant's distortion is. **Turn**, **Tilt**, **Density** (mesh lines), **Line** (thickness), **Glow**, **Audio**."],
     ["Male Head", "A male head and shoulders: square jaw, heavy brow, cropped hair, Adam's apple. Same **Variant** list and controls as Wireframe Head."],
     ["Female Head", "A female head and shoulders: high cheekbones, full lips, hair swept back into a long fall. Same controls as Wireframe Head."],
     ["Face to Face", "A male and a female profile facing each other — the space between them becomes a vase-like silhouette. Try Style 10 with Backdrop 1."],
     ["Face Morph", "One head that morphs **Human → Android → Skull → Alien → Male → Female** (**Morph** 0–5); **Auto Morph** keeps it moving. **Cycle** drifts the colour."],
     ["Head Orbit", "A ring of heads circling around you (**Count** 2–8), morphing like Face Morph."],
     ["Floating Heads", "A field of disembodied heads drifting and turning."],
     ["Android Head", "A cybernetic head with a glowing visor, headphone discs and an exposed ringed neck. **Eye Glow** drives the visor (try it on the beat)."],
     ["Cyber Skull", "A skull with eye sockets, nasal cavity and teeth, turning by default."],
     ["Kaleido Faces", "The morphing head seen through a kaleidoscope (**Segments**); **Fractal** repeats it inwards for ever, **Zoom** and **Rotate** move the pattern."]),
   H("Alien Intelligence"),
   P("A family built around one idea: something non-human, watching and thinking. Combine its members on several layers — an Alien Mind behind a Grey Alien, "
     "Alien Eyes over a UFO scene — for a whole alien set."),
   T(["Generator", "What it is and how to play it"],
     ["Grey Alien", "The classic grey: a huge inverted-teardrop cranium, a narrow face tapering to a tiny chin, enormous glossy black almond eyes slanting up to the temples, two small nostrils, a lipless mouth and a long thin neck. Same **Variant** list as Wireframe Head. **Eye Glow** lights the eyes from inside (0 = pure black lenses); **Blink** blinks every N beats (0 = never). Style 13 (Skin) and 14 (Grain) give photographic looks."],
     ["Alien Hologram", "A grey alien bust as a flickering hologram over a wire floor."],
     ["Alien Choir", "A ring of alien heads around you, blinking in time."],
     ["Alien Eyes", "**Variant**: 0 the pair (in a faint head outline), 1 a swarm of eyes blinking on their own, 2 third-eye mandala (rings of eyes around one great eye), 3 watchers (pairs open in the dark on the beat, stare and fade). **Gaze** makes them look around, **Pupil Glow**, **Iris** rings, **Size**, **Spin**."],
     ["Alien Mind", "Abstract intelligence inside an alien skull outline. **Variant**: 0 neurons (signals race between nodes on the beat), 1 hive lattice (a wave of thought crosses a hex grid), 2 telepathy (waves of thought flowing out), 3 thought glyphs (rings of signs orbiting the head). **Fire** sets how fast signals fire."]),
   H("UFOs & Spacecraft"),
   T(["Generator", "What it is and how to play it"],
     ["Flying Saucer", "**Variant**: 0 hover, 1 ring drive (two rotating outer rings), 2 tractor beam over a grid, 3 over a wireframe landscape, 4 portal jump (flies through a swirling ring portal every 16 beats), 5 energy discharge (rotating antennae with crackling arcs). **Lights** runs the chase lights round the rim, **Beam** the tractor beam, **Warp** makes it shoot away and come back every N beats (0 = never) — sudden acceleration and disappearance, locked to the tempo. **Camera** raises the view."],
     ["UFO Formation", "Up to eight saucers moving independently. **Variant**: 0 V formation, 1 swarm, 2 orbit, 3 crossing (sudden bursts of speed). **Backdrop**: 0 stars, 1 synthwave, 2 alien sky with a moon."],
     ["Alien Craft", "Geometric spacecraft. **Variant**: 0 black triangle, 1 octahedral probe with rings, 2 cigar mothership with light strips, 3 ring station, 4 crystal mothership (two interlocked tetrahedra). **Fly-by** sends it past the camera."]),
   H("Alien Worlds"),
   T(["Generator", "What it is and how to play it"],
     ["Alien Horizon", "**Variant**: 0 a ringed planet rising over a wire landscape, 1 fast wire-terrain flight, 2 ringed planet in space, 3 orbital system (planets on their orbit lines), 4 floating monoliths, 5 sci-fi atmosphere grid (a vector dome over the world). **Planet Size**, **Rings**, **Moons**, **Terrain**, **Grid**, **Sky**. Style 0 paints the planet; other styles draw it as a wire globe."],
     ["Dimensional Portal", "**Variant**: 0 gate (chevron ring lighting up beat by beat around a swirling event horizon), 1 vortex, 2 cosmic energy (plasma filaments), 3 rift (a tear in space opening on the beat). **Arcs** adds crackling energy."]),
   H("Vector Geometry"),
   T(["Generator", "What it is and how to play it"],
     ["Vector Solids", "True edge-drawn wireframes, like an old vector display. **Variant**: 0 cube, 1 nested cubes, 2 pyramid, 3 octahedron, 4 star tetrahedron, 5 icosahedron, 6 tesseract (a 4D cube turning through the fourth dimension), 7 cube swarm. **Spin X / Y / Z**, **Copies** (objects orbiting together), **Perspective**, **Pulse** (size kick on the beat)."],
     ["Vector Corridor", "**Variant**: 0 polygon corridor (**Sides**), 1 hyperspace tube with light streaks, 2 vector labyrinth seen from above, 3 endlessly expanding concentric polygons, 4 grid world (an infinite lattice of light). **Twist**, **Turn**, **Pulse** (light waves on the beat)."],
     ["Math Sculpture", "**Variant**: 0 sphere, 1 torus (with **Twist**), 2 Möbius strip, 3 interlocking rings, 4 gyroid shell, 5 fractal (Sierpinski), 6 impossible triangle (only closes from its fixed viewpoint). **Density** sets the wire mesh, **Thickness** the solids."]),
   H("Playing them live"),
   L("**Switch instantly**: tap another clip — with Launch quantise and a transition (Master tab) the change lands on the beat.",
     "**Step through designs**: MIDI-learn or macro the **Variant** and **Style** sliders; they snap to whole numbers.",
     "**Randomise**: 🎲 on the source card rolls new settings (Audio and Mix stay as they are); ↶ undoes the roll.",
     "**Triggered events**: Warp (saucers), Blink (aliens), Fire (Alien Mind) and Pulse (vector shapes) are tempo-locked events. Map a momentary MIDI button (CC 127 / 0) to **Eye Glow**, **Beam**, **Effect** or **Size** for hits you play by hand.",
     "**Freeze / unfreeze** with the FREEZE pad; **speed** each clip, layer or the master; every generator loops seamlessly because it is driven by the clock.",
     "**Modulate**: tap ~ beside any parameter — Effect on Low makes heads break up with the bass; Lights on Beat flashes the saucers."),
   H("Presets"),
   P("**DMT Cymatics · Pack 3 · Cybernetic & Alien** has a ready-made look for every family: Neon Mind Mesh, Phosphor Dreamer, Contour Ghost, Chrome Oracle, "
     "Duotone Android, Skull Transmission, Morph Machine, Grey Visitor, Alien Choir, Alien Signal, The Watchers, Hive Mind, Third Eye Mandala, Abduction, "
     "Synth Fleet, Crystal Mothership, Planet Rise, Stargate, Vector Merkaba, Tesseract CRT, Hyperspace Run, Impossible Object, Male Mesh, Female Hologram, "
     "Face to Face, Roswell Archive and Visitor Portrait."))

ch("Maya & Aztec: sun stone, masks, pyramids and friezes", "The Mesoamerican family, in 2D and 3D.",
   P("The **Maya & Aztec** family sits under its own heading in Sources. Each design comes in a flat 2D version and a raymarched 3D version, all drawn "
     "procedurally from the classic vocabulary of ancient Mesoamerican art: calendar rings and day-sign cartouches, sun rays, fire-serpent bands, "
     "goggle-eyed rain-god masks, stepped frets and terraced pyramids. Everything is tempo-locked: day signs light up one per beat, terraces one per beat, jaws open on the kick."),
   T(["Generator", "What it is and how to play it"],
     ["Sun Stone", "The carved calendar stone in relief, 2D: a central face with its tongue out, the four movements, twenty day-sign cartouches, a beaded band, eight sun rays and two fire serpents meeting at the bottom. **Style**: 0 blue stone, 1 gold, 2 jade, 3 neon outline, 4 ink stamp. **Rings** counter-rotates the rings (a cryptex), **Spin** turns the whole stone, **Light** sweeps the light round so the carving moves, **Depth** the relief, **Chase** lights the day signs one per beat, **Wear** weathers the stone."],
     ["Sun Stone 3D", "The same stone as a real slab in space, tilting and orbiting. **Explode** pulls the rings apart into floating layers (try it on Low). **Tilt**, **Orbit**, the same styles."],
     ["Rain God Mask 3D", "A turquoise mosaic rain-god mask: goggle rings round glowing eyes, fangs and teeth, a crown of slabs with gold studs, a rope band, red ear spools with gold rings, white scrolls and feathers. **Style**: 0 painted, 1 jade, 2 gold, 3 stone, 4 obsidian, 5 neon wire. **Jaw** opens the mouth on the beat, **Eye Glow** (eyes flicker with the music), **Tiles** sets the mosaic grout. **Backdrop**: 0 none, 1 sun rays, 2 stepped ring, 3 smoke."],
     ["Codex Masks", "Flat 2D masks, like codex paintings, stickers and prints. **Variant**: 0 rain god (turquoise, glowing eyes, fangs), 1 sun emblem (round black-and-white emblem), 2 warrior (headdress with stepped frets, grimace), 3 triple skull (a skull between two masks), 4 feather mask (rainbow feather crown). **Look**: 0 the design's own, 1 colour, 2 ink (black and white), 3 blue sketch on paper. **Jaw**, **Sway**, **Line** (outline weight)."],
     ["Step Pyramid 3D", "A nine-terrace pyramid with four stairways, serpent balustrades and a temple, in a landscape with sky, clouds and real shadows. **Style**: 0 day, 1 sunset, 2 neon night (each terrace outlined; the beat lights one level after another), 3 equinox (a low sun casts the serpent of light down the balustrade), 4 gold. **Orbit**, **Turn**, **Height**, **Distance**, **Sun** (time of day), **Beams** (light shafts from the temple on the beat)."],
     ["Pyramid Glyph", "The pyramid as a flat elevation drawing with a sun and rays over a scrolling grid. **Style**: 0 neon outline, 1 sunset silhouette, 2 codex colours, 3 ink. **Chase** lights the terraces on the beat."],
     ["Temple Frieze", "Scrolling bands of carved relief: stepped frets, zigzag serpents, jade discs and woven mats, each band moving the other way. **Style**: 0 stone, 1 gold, 2 neon, 3 painted codex colours, 4 jade. **Scale**, **Light**, **Depth**, **Tilt**."]),
   H("Presets"),
   P("**DMT Cymatics · Pack 4 · Maya & Aztec**: Sun Stone, Golden Calendar, Neon Calendar, Calendar Explosion, Jade Calendar, Rain God, Gold Idol, Neon Idol, "
     "Codex Rain God, Sun Emblem, Triple Skull Sketch, Feather Mask, El Castillo, Serpent Equinox, Neon Temple, Pyramid Sunrise, Codex Pyramid, Temple Frieze "
     "and Painted Codex Bands."))

ch("Illustrated icons: nature, robots, studio, Egypt and Aztec", "Hand-drawn style families with six switchable looks.",
   P("Five families of illustrated drawings sit under their own headings in Sources: **Nature & Animals**, **Robots & Mechs**, **Retro Future & Studio**, "
     "**Ancient Egypt** and the **Aztec Icons** generator in Maya & Aztec. Every generator holds several drawings (its **Variant** control), and every "
     "drawing can be shown in six styles. All of them move: flowers sway, tails swish, eyes blink, speaker cones pump with the bass, keys and pads light from the spectrum."),
   T(["Style", "Look"],
     ["0 Cartoon", "Flat colour, thick ink outline and a soft shadow on navy."],
     ["1 Illustrated", "Shaded colour with engraved hatching on aged paper, in a double frame."],
     ["2 Wireframe", "A blueprint hologram: glowing outlines and contour lines on a navy grid."],
     ["3 Neon", "Coloured neon tubes on black."],
     ["4 Gold", "Gold relief with jewel inlays (turquoise and lapis stay coloured) on black."],
     ["5 Woodcut", "Two-tone block print, indigo on cream."]),
   T(["Control", "What it does"],
     ["Variant", "Which drawing."],
     ["Style", "One of the six looks above."],
     ["Tiles", "1 shows one drawing; 2–4 lay the drawings out as a sticker sheet, each cell showing the next Variant."],
     ["Mix Styles", "With Tiles above 1, gives every cell a different style."],
     ["Size", "How large the drawing is in its frame."],
     ["Motion", "How much it moves (0 still)."],
     ["Audio", "How strongly the bass, treble and beat drive it."],
     ["Hue", "Turns every colour of the drawing round the colour wheel."],
     ["Line", "Outline weight."],
     ["Detail", "Hatching and contour-line density."],
     ["Backdrop", "0 the style's own, 1 black (for Add blending), 2 light, 3 sun rays, 4 medallion disc."],
     ["Glow", "Halo and light strength (Wireframe, Neon, eyes and lights)."]),
   T(["Generator", "Variants"],
     ["Blossoms", "Rose, sakura branch (petals fall), hibiscus, lotus, sunflower."],
     ["Leaves & Plants", "Monstera leaf, fern, palm, mushrooms, cactus."],
     ["Waves & Water", "Curling wave (woodcut by default), rolling swells at sunset, water drop and ripples."],
     ["Cats & Big Cats", "Tabby cat, tiger, lion — the big cats roar on the beat."],
     ["Wild Animals", "Panda with bamboo, giraffe, gorilla (beats its chest on the beat)."],
     ["Tropical Birds", "Macaw, toucan, peacock (the eyes of the tail shine with the treble), flamingo."],
     ["Mantis & Insects", "Praying mantis (strikes on the beat), butterfly."],
     ["Cute Robots", "Screen-face bot (smiles on the beat), tin robot with dials, ball robot, astronaut bot, TV-head bot with a live spectrum."],
     ["Battle Robots", "Heavy mech (cannons fire on the beat), chrome skull android, spider bot, combat drone."],
     ["Aloha Portrait", "Island portrait with flower crown, lei and hibiscus, and an android version."],
     ["Robot Arms", "Pick-and-place arm, welding arm with sparks, an assembly line of three arms."],
     ["Ray Guns", "Finned classic, coil blaster, long rifle — the beam fires on the beat."],
     ["Sound System", "Dub stack, single bass bin, speaker pyramid: cones pump with the bass, horns with the treble."],
     ["Synths & Modular", "Keyboard synth (keys light from the spectrum, scope shows the waveform), modular rack with swaying patch cables, a pad groovebox running a 16-step chase."],
     ["Satellites", "Solar-wing satellite over the Earth, dish satellite sending pulses, a satellite orbiting a planet."],
     ["Hieroglyph Wall", "Scrolling painted registers, vertical columns, a cartouche."],
     ["Egyptian Icons", "Pharaoh mask, winged scarab with sun disk, ankh, eye, pyramids at sunset."],
     ["Aztec Icons", "Feathered serpent, jaguar in a mosaic ring, eagle warrior, sun medallion (a day sign lights per beat), feather headdress."]),
   P("Tip: put Tiles on 3 and Mix Styles on, then modulate **Variant** with a slow LFO for an ever-changing icon wall."))

# ------------------------------------------------------------------------------------------------ 8
FX_DESC = [
 ("Transform & Distort", [("Smooth Transform", "Scale, rotate and move."), ("Scale", "Grows or shrinks the clip about its centre. **Scale** below 1 shrinks it and the space around it turns transparent, so the layers underneath show through; above 1 enlarges it. **Width / Height** stretch one axis, **X / Y** move it, **Beat Pulse** bumps the size on each beat, and **Tile** (off, repeat, mirror) fills the frame with copies instead."), ("Position", "Places the picture as a plane in 3D. **X / Y / Z** move it (Z+ toward you). **Orbit Size** is the radius of the circle it turns around (0 = turns in place). The **Yaw, Pitch and Bank** dials rotate it. **Motion** animates one rotation (**Axis**: yaw, pitch or bank): 0 off, 1 **loop** (keeps turning at **Speed**), 2 **ping-pong** (swings ±**Range** degrees and back). **Tile** repeats the picture instead of showing black around it."), ("Shifty", "RGB offset."), ("Space Warper", "Wavy space distortion."),
   ("Screen Shake", "Camera shake."), ("Crop", "Crops each edge."), ("Spin 3D", "Tilts the picture in 3D and spins it."),
   ("Kaleidoscope", "Mirror segments around the centre (2–24). **Zoom** goes in or out, **Drift** moves the centre slowly for ever-changing patterns, **Beat Spin** kicks the rotation on every beat."), ("Mirror", "Horizontal, vertical or quad mirror.")]),
 ("Stylize & Glitch", [("Reducto", "Pixelate and posterise."), ("VHSifyer", "Tape scanlines, chroma bleed, noise and warp."),
   ("Total Visual Annihilation", "Block glitching."), ("Vignette", "Darkens the edges."), ("Goo", "Liquid wobble."),
   ("Colorize", "Hue, saturation, brightness, contrast."), ("Strobe", "Flashes on the tempo.")]),
 ("Generative & Composite", [("FeedbackPro", "Zooming, rotating video feedback trails."), ("Beat Stutter", "Grabs a slice of the picture and repeats it in time with the beat — **Rate** from 1/32 to 1 bar. Each **Length** of beats stutters with the chosen **Chance**, so it fires now and then rather than all the time; **Reverse** plays the slice backwards and **Mix** blends it with the live picture."), ("SlitScanner", "Time-slice smear from the last 32 frames."),
   ("Particle System", "Particles emitted from bright areas."), ("Luma Mask", "Hides dark (or bright) areas."),
   ("RGB Mask", "Keeps chosen colour channels."), ("Alpha Mask (Circle)", "Circular mask.")]),
 ("Processors · Image", [("Pixel Sort", "Bright (or, with **Invert**, dark) runs of pixels smear into sorted-looking streaks along the **Angle**; **Threshold** decides which pixels sort, **Length** how far; **Audio** lengthens the streaks on the beat."), ("RGB Pulse", "Splits red and blue apart on every kick (**Kick**), with a little zoom punch and a flash; **Amount** sets a constant split and **Angle** its direction."), ("Edge Detect", "Sobel edges, in white or the image's colours."), ("Blur", "Gaussian blur."), ("Sharpen", "Crisper detail."),
   ("Emboss", "Raised relief."), ("Bloom", "Glow from bright areas."), ("Zoom Blur", "Radial speed blur."), ("Directional Blur", "Motion blur at an angle."),
   ("Halftone", "Print-style dots."), ("Dither", "Ordered dithering."), ("Toon", "Flat colour bands with ink edges."), ("Film Grain", "Moving grain."),
   ("CRT", "Curved screen with scanlines."), ("Trails", "Fading echoes of previous frames."), ("Luma Displace", "Brightness pushes pixels sideways."),
   ("Scanline Relief", "Rutt-Etra style: horizontal lines lifted by brightness, turning any picture into a line landscape."),
   ("Chromatic Aberration", "Splits red and blue apart like a cheap lens: radial from the centre or along an angle. Modulate Amount from the kick for hits."),
   ("Tilt Shift", "Depth-of-field blur: a sharp **Band** at the **Focus** height (turn it with **Angle**) and soft round bokeh everywhere else; **Bokeh** makes bright points bloom into discs."),
   ("Star Glints", "Cross-shaped light glints (2, 3 or 4 **Points**) on everything brighter than the **Threshold**; **Length**, **Strength**, **Angle**, and **Tint** (0 colour, 1 white)."),
   ("Luma Bokeh", "Fake depth of field: dark areas are treated as far away (or bright ones, with **Far**) and blurred into round bokeh, while the **Focus** depth stays sharp."),
   ("Wire Mesh", "Turns the picture into a mesh of lines in both directions, bent by brightness (**Height**). **Colour**: 0 neon (Hue), 1 the picture's own colours, 2 white; **Mix** keeps some of the original underneath.")]),
 ("Processors · Colour & Key", [("Palette Snap", "Forces any source into 3–5 colours, from dark to bright. **Scheme**: 0 triad, 1 neighbouring hues, 2 complementary pairs, 3 split, 4 fire. **Hue** turns the palette, **Dither** adds a fine pixel mix between bands, **Cycle** rotates the palette with the beat."), ("Hue Cycle", "Rotates every colour once every **Bars** bars, locked to the tempo; **Steps** jumps once per beat instead of sliding. **Saturation** boosts or calms the colour."), ("Threshold", "Black and white cut-off."), ("Invert", "Negative."), ("Levels", "Black point, white point, gamma."),
   ("Hue / Saturation", "Hue shift, saturation, lightness."), ("Chroma Key", "Keys out a colour (green screen)."), ("Gradient Map", "Maps shadows and highlights to two hues."),
   ("Solarize", "Partial inversion."), ("Monochrome", "Greyscale or sepia."), ("Channel Swap", "Swaps colour channels."), ("Thermal", "Heat-camera colours."),
   ("Liquid Chrome", "Turns the picture into polished chrome: brightness becomes surface relief that reflects banded light. **Depth**, **Bands**, **Tint Hue**, **Tint**, **Mix** and **Speed**."),
   ("Thin Film", "Oil-slick / liquid-chrome colouring: brightness and edges become shifting iridescent bands (**Bands**, **Speed**, **Hue**). **Keep Darks** keeps black areas black; **Chrome** adds white highlights.")]),
 ("Processors · Warp", [("Mutate", "An organic, living distortion that bends and melts the picture like liquid; **Melt** makes it drip downward, **Scale** and **Speed** change the flow, **Audio** makes it surge with the bass."), ("Grid Warp", "Bends the picture with bulges and waves and draws the warped grid over it (**Lines** 0 hides the grid)."), ("Tile", "Repeat (and mirror) the picture."), ("Polar Coordinates", "Wraps the picture into a circle."), ("Lens", "Barrel / pincushion."),
   ("Twirl", "Whirlpool twist."), ("Ripple", "Water ripples."), ("Bulge / Pinch", "Magnify or pinch the centre.")]),
 ("Transform & Fulldome", [
   ("360 Reorient", "Turns a 360° (equirectangular) picture smoothly in any direction: **Yaw**, **Pitch**, **Roll**, with **Auto Yaw** / **Auto Pitch** for slow continuous turns. The result is still a 360° picture, so it can go on to Fulldome Master."),
   ("360 View", "Looks around inside a 360° picture with a virtual camera — **Yaw** (left / right), **Pitch** (up / down), **Roll**, **FOV** (lens width), **Auto Pan** and a hand-held **Wobble**. Turns a 360° source into a normal flat view."),
   ("Fulldome Master", "Makes a domemaster: the round fisheye frame planetariums and fulldome projectors play. **Input**: 0 a 360° picture, 1 any flat picture wrapped around the dome (**Tiles** times), 2 a flat picture placed at the front. **Dome FOV** (180° = hemisphere), **Tilt** for tilted domes, **Spin** / **Auto Spin**, **Front FOV** for input 2, **Mask** blacks out the corners and **Edge** softens the rim. Use a square output resolution for the dome master."),
   ("Flat to 360", "Wraps a flat picture into a 360° frame so the 360 tools can use any source: **Mode** 0 wraps it around like a cylinder (**Tiles**, **Height**, **Offset**, **Mirror** hides the seams), 1 places it at the front (**FOV**)."),
   ("Little Planet", "The \"tiny planet\" view of a 360° picture: the ground curls into a sphere. **Zoom**, **Spin** / **Auto Spin**, **Tilt**; **Invert** looks up into a tunnel of sky instead.")]),
 ("Sci-Fi · Wireframe", [
   ("Wireframe", "Turns any picture into neon lines. **Mode**: 0 edges, 1 edges plus a surface grid bent by brightness, 2 the grid only (a mesh extracted from the picture). **Hue** −1 keeps the picture's colours."),
   ("Triangulate", "Low-poly triangles, each filled with the colour under it, with glowing edges; **Jitter** and **Animate** move the vertices."),
   ("Point Cloud", "The picture as a grid of dots sized and lifted by brightness, tilted in perspective (**Depth**, **Tilt**)."),
   ("Surface Grid", "A wire grid in both directions lifted by brightness, with a travelling **Wave** (animated vertex displacement)."),
   ("Vector Outline", "Contour lines of brightness, like a vector plotter; **Shift** makes them crawl."),
   ("Vertex Shake", "Geometric distortion: the picture is cut into a mesh whose corners shake (harder on the beat); **Edges** shows the mesh.")]),
 ("Sci-Fi · Futuristic", [
   ("Hologram", "Blue (any **Hue**) holographic projection: scanlines, interference band, flicker, glitch jumps and a ghost image."),
   ("Vector CRT", "A curved vector monitor with **Persistence** (phosphor afterglow from previous frames), **Phosphor** colour (green, amber, white, blue or the picture's own), bloom and line pattern."),
   ("RGB Separation", "Channel split along an angle or radially (chromatic aberration), kicking on the beat."),
   ("Data Fragment", "**Mode**: 0 block shuffle, 1 datamosh-style smear, 2 pixel displacement — blocks fire with **Amount**, more on the beat."),
   ("Scan Distort", "Scanline wobble, a scanning bar that distorts as it passes, digital noise and line pattern."),
   ("Cyber Flicker", "Tempo-locked flicker: drops, chromatic bursts, noise and channel swaps every **Rate** beats."),
   ("Spectral Ghost", "Temporal echo: earlier frames linger as ghosts, drifting and shifting hue."),
   ("Radial Spin Warp", "A rotating radial distortion with **Spokes**, kicking on the beat.")]),
 ("Sci-Fi · Alien", [
   ("Portal Warp", "Pulls the picture into a swirling dimensional portal with a glowing rim."),
   ("Gravity Lens", "A black hole that bends the picture around it (Einstein ring), drifting in orbit."),
   ("Energy Field", "Crackling alien energy along the edges of the picture and a pulsing aura."),
   ("Beam Warp", "A UFO tractor beam: a cone of light that lifts and ripples the picture inside it (**Position** moves it)."),
   ("Biomorph", "Organic, biomechanical flow with ribbed relief and a wet sheen."),
   ("Xeno Interference", "Moiré interference bands, inverted stripes and flashing alien glyphs."),
   ("Energy Waves", "Pulsating rings of energy sweep out from the centre, displacing the picture."),
   ("Space Warp", "Spatial warping with an optional glowing warp grid."),
   ("Cosmic Trails", "Feedback trails that spiral outward with sparkles — anything moving leaves a comet tail.")]),
 ("Processors · Tunnel", [("Tunnel Map", "Maps the picture onto the walls of a tunnel."), ("Droste Zoom", "Infinite recursive zoom with spiral."),
   ("Vortex Tunnel", "Swirls the picture into a vortex.")]),
]
blocks = [P("Effects process the picture that flows into them. Add them from the Effects library or **+ Effect**; they apply to the current "
            "target: the selected clip, its layer (Layer tab) or the master (Master tab). In each card: ◀ ▶ reorder, ON/OFF bypasses, ✕ removes. "
            "Code effects show **</>** to open their code.")]
for group, items in FX_DESC:
    blocks.append(H(group))
    blocks.append(T(["Effect", "What it does"], *items))
ch("Effects and processors", "Every effect, what it does, and where to put it.", *blocks)

# ------------------------------------------------------------------------------------------------ 9
ch("Audio reactivity", "Sources of movement, the ~ button, and building your own modifiers.",
   H("Inputs"),
   P("Audio React → Input: Demo beat, Microphone / audio interface, Audio file, Track (timeline), Vektur VJ plug-in (AUv3 bridge) or, inside a host, the host track. "
     "**Input gain** and **Beat sense** tune the analysis."),
   H("What is measured"),
   T(["Source", "Meaning"], ["LOW / MID / HI", "Energy in the bass (20–150 Hz), mids (150–2000 Hz) and highs (2–12 kHz), 0–1."],
     ["LVL", "Overall loudness."], ["BEAT", "A pulse on every beat of the tempo clock that decays quickly."],
     ["LFO1 – LFO4", "The set's four tempo-synced LFOs (see below). LFO 1 starts as a sine wave, one cycle per bar."], ["PITCH", "The pitch of the strongest single note (55 Hz – 1.76 kHz), 0–1."]),
   H("Linking a parameter"),
   P("Tap the **~** beside any slider: it steps through LOW, MID, HI, LVL, BEAT, LFO1–LFO4, BRITE, FLUX, PITCH and then your own modifiers. An **amount** slider "
     "appears: positive pushes the value up, negative down. The small marker on the slider shows where the sound is pushing it right now. "
     "Long-press ~ to create a new modifier."),
   H("The four LFOs"),
   P("Audio React → **LFOs** holds four LFOs that any parameter can follow (choose **LFO 1–4** from the **~** menu). Pick one with the LFO 1–4 buttons; each shows its level as it moves."),
   T(["Setting", "Choices"],
     ["Shape", "Sine, Triangle, Saw up, Saw down, Square, Pulse 25%, Half sine, Exp rise, Exp decay, Bounce, Stairs 4, Random S&H, Smooth random, or **Draw**."],
     ["Draw", "Choose **Draw**, then drag across the picture of the wave to draw your own shape. It plays left to right over one cycle and is saved with the set."],
     ["Cycle", "1/16, 1/8, 1 beat, 2 beats, 1 bar, 2 bars, 4 bars or 8 bars, locked to the tempo."],
     ["Plays", "**Once**, **Twice**, **4 times** or **Loop**. A counted LFO runs that many cycles from its restart, then holds its last value — good for one-shot sweeps, rises and drops."],
     ["Restart", "A counted LFO restarts when a clip or scene launches (switch off **Restart when a clip or scene launches** to keep it running). **↻** at the top of the card restarts all four now."],
     ["Phase", "Shifts where the cycle starts, so two LFOs can move against each other."]),
   P("Old sets open with their LFO as LFO 1, unchanged. In expressions, use **lfo** (or **lfo1**), **lfo2**, **lfo3** and **lfo4**."),
   H("Modifiers you build yourself"),
   P("Code → **+ New audio modifier**, or Audio React → Modifiers. Every modifier has an **Output** stage: Smooth (seconds), Curve, Min, Max and Invert."),
   T(["Type", "Settings", "Good for"],
     ["Envelope follower", "Follows LOW / MID / HIGH / LEVEL / PITCH with Attack and Release in ms and Gain", "Smooth bass swells, slow-release glows"],
     ["Beat envelope", "Fires every 1/16 … 4 bars (with offset) or on each detected kick, then decays", "Flashes and glitch sweeps exactly on the beat"],
     ["Synced LFO", "Sine, triangle, saw, square or random S&H; cycle from 1/16 to 8 bars; phase", "Tempo-locked camera moves and colour cycles"],
     ["Step sequencer", "16 steps you draw, length, rate (1/2 beat … 1/16), glide", "Rhythmic patterns that repeat with the music"],
     ["Pitch tracker", "Low / high Hz range and minimum confidence", "Letting a singer or lead line drive colour or position"],
     ["Expression", "A formula over the live values (see *Expression language*)", "Anything else"]),
   H("Examples"),
   L("Strobing on 16ths only in the last bar of 4: Expression `bar > 0.75 ? sq(beats * 4) : 0`.",
     "Bass zoom with a soft tail: Envelope follower on LOW, Attack 5 ms, Release 600 ms → drive Smooth Transform · Scale.",
     "Glitch sweep every 2 bars: Beat envelope, every 2 bars, decay 400 ms → drive Total Visual Annihilation · Amount.",
     "Melody colour: Pitch tracker 100–800 Hz, Smooth 0.1 s → drive a generator's Hue."),
   H("Tempo sources"),
   P("SYNC cycles INT → AUDIO → MIDI (→ HOST in a plug-in). MIDI follows MIDI clock (Start / Stop / Continue / Song Position) from a DAW, drum machine or another app. "
     "A song playing on the timeline always takes over (TRACK)."))

# ------------------------------------------------------------------------------------------------ 10
ch("Code Lab: live-coding sources and effects", "Write GLSL or ISF, see it live, and how it runs on iPad.",
   P("Code Lab is where you make your own generators (**sources**) and **effects** from scratch, or adapt shaders you find. Open it from the **Code** rail button. "
     "The editor docks under the monitors, so the output keeps playing while you type; **Expand** makes it full screen."),
   H("Two languages"),
   T(["Language", "Looks like", "Use it for"],
     ["GLSL (Shadertoy style)", "`void mainImage(out vec4 fragColor, in vec2 fragCoord)` with iTime, iResolution, iChannel0–3", "Writing from scratch, pasting Shadertoy shaders"],
     ["ISF", "A GLSL shader with a JSON header listing its inputs", "Importing shaders from Drambo, isf.video, VDMX, Synesthesia"]),
   H("Your first source"),
   C("""
// A pulsing circle. Controls are uniforms with "min, max, default" comments.
uniform float uSize;   // 0.05, 0.5, 0.2
uniform vec3 uColour;  // color 0.2, 0.8, 1.0

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 p = (fragCoord - 0.5 * iResolution.xy) / iResolution.y;  // centre, aspect-correct
  float r = uSize * (1.0 + iKick * 0.5);                          // grows on the beat
  float d = smoothstep(r, r - 0.01, length(p));                    // 1 inside the circle
  fragColor = vec4(uColour * d * (0.5 + iLow), 1.0);               // brighter with the bass
}
"""),
   P("Choose **GLSL** and **Source**, type, and the picture appears as you go. **Add source** puts it into the selected slot. Its controls appear in the "
     "inspector as normal sliders — with ~ audio modulation, MIDI learn and macros."),
   H("Your first effect"),
   C("""
// Invert the incoming video on every kick. iChannel0 is the input.
uniform float uMix; // 0, 1, 1

void mainImage(out vec4 fragColor, in vec2 fragCoord) {
  vec2 uv = fragCoord / iResolution.xy;
  vec4 c = texture(iChannel0, uv);
  fragColor = vec4(mix(c.rgb, 1.0 - c.rgb, uMix * iKick), 1.0);
}
"""),
   H("Controls"),
   T(["Declaration", "Becomes"],
     ["`uniform float uAmt; // 0, 2, 0.5`", "A slider from 0 to 2, default 0.5"],
     ["`uniform int uMode; // 0, 3, 1`", "A stepped slider"], ["`uniform bool uOn; // 1`", "A switch (default on)"],
     ["`uniform vec2 uPos; // 0, 1, 0.5, 0.5`", "X and Y sliders"],
     ["`uniform vec3 uTint; // color 1, 0.5, 0`", "R, G, B sliders"], ["`uniform vec4 uV; // -1, 1, 0`", "X, Y, Z, W sliders"]),
   H("Built-in values"),
   T(["Name", "Meaning"],
     ["iResolution", "Size of the picture in pixels (vec3)."], ["iTime / iTimeDelta / iFrame", "Seconds since the clip started, frame time, frame count."],
     ["iDate, iMouse, iFrameRate, iSampleRate", "As on Shadertoy (iMouse is 0)."],
     ["iChannel0–3, iChannelResolution", "Textures (see Channels)."],
     ["iBPM", "Tempo."], ["iBeat / iBar", "Beats / bars since start (continuous)."], ["iBeatPhase / iBarPhase", "Position within the beat / bar, 0–1."],
     ["iLow, iMid, iHigh, iLevel", "Audio energy, 0–1."], ["iKick", "Beat pulse, 1 on the beat then decaying."], ["iPitch", "Tracked pitch, 0–1."]),
   P("ISF shaders get the same transport and audio values, plus ISF's own TIME, RENDERSIZE, PASSINDEX, FRAMEINDEX, DATE and IMG_PIXEL / IMG_NORM_PIXEL / IMG_SIZE."),
   H("Channels (GLSL)"),
   T(["Setting", "iChannel gives you"],
     ["Input", "The incoming video (effects) — black for sources."],
     ["Audio", "A 256×2 sound texture: y = 0.25 is the spectrum, y = 0.75 the waveform (Shadertoy's layout)."],
     ["Feedback", "This shader's previous frame — for trails, echoes and reaction-diffusion."],
     ["Noise", "A 256×256 RGBA noise texture that repeats."], ["None", "Black."]),
   P("Defaults: iChannel0 Input, iChannel1 Audio, iChannel2 Feedback, iChannel3 Noise. Change them with the pickers above the code."),
   H("Live coding"),
   L("With **Live** on, the shader recompiles a moment after you stop typing (or press ⌘↵).",
     "If there is an error, the **last working version keeps running** on screen; the error appears in the log and the line is marked ● in the gutter.",
     "Shaders already in use can also be edited from the **Code** card in the inspector — a small code block that updates live; **Expand** opens Code Lab.",
     "**Templates**: Raymarch 3D, Audio Rings, Polar Noise, Feedback Warp, Beat Glitch, Scanlines + Aberration, empty source / effect, ISF generator / filter."),
   H("Importing and exporting"),
   L("**Import shader**: .fs / .isf files are read as ISF; .glsl / .frag / .txt without a header as GLSL (an effect if it uses iChannel0). Shaders with errors open in Code Lab.",
     "Pasting from Shadertoy: single-pass shaders work as they are; set the channels to match what the shader expects.",
     "**Export .glsl / .fs** saves the code. Shaders are also saved inside your set and in your personal shader library.",
     "**Export FFGL…** writes the source of an FFGL plugin (C++ and CMake) for Resolume Avenue / Arena on a Mac or PC — see below."),
   H("How it runs on iPad"),
   P("Your GLSL never runs as app code. Vektur VJ's own translator (written for this app) converts it to Metal Shading Language, and iPadOS builds it for the GPU "
     "with Apple's public Metal API — the same way games and apps such as Drambo turn shaders into GPU code on the device. Nothing is downloaded, and no CPU code is "
     "ever compiled or run. The translator is checked by running translated shaders and comparing every pixel with the original GLSL."),
   H("Limits"),
   L("Single-pass GLSL; ISF shaders may use several passes and persistent buffers.",
     "Not supported: multiple render targets, integer textures, `inout` on swizzles, matrix-from-matrix constructors, global initialisers that read uniforms (GLSL ES does not allow them either).",
     "Shaders that make noise with `fract(sin(x) * 43758.5)` look slightly different on every GPU — that's normal."),
   H("FFGL export"),
   P("FFGL plugins are desktop plug-ins, so Vektur VJ exports their **source**: copy the folder into the FFGL SDK (github.com/resolume/ffgl) under source/plugins, "
     "build, and put the plugin in Resolume's Extra Effects folder. Controls become FFGL parameters; iLow / iMid / iHigh come from Resolume's audio; the Feedback channel "
     "is not available in FFGL. The README in the export explains each step."),
   H("Presets that bring their own code"),
   P("Four presets in **DMT Cymatics · Pack 2** are built on Code Lab GLSL. Loading one adds its shader to the set (once — loading it again reuses it), "
     "so you can open it in Code Lab, change it live, and save your own version."),
   T(["Preset", "Code Lab shader"],
     ["Hyperspace Lattice", "**Hyperspace Lattice** source: an endless raymarched neon lattice that lurches forward on the beat."],
     ["Liquid Mandala", "**Liquid Mandala** source with the **Chromatic Ripple** effect (RGB-split rings that pulse out on each kick)."],
     ["Prism Tunnel", "Polygon Tunnel through the **Prism Shift** effect (a spinning glass prism whose facets split on the kick)."],
     ["Dome Nebula", "**Nebula 360**, a seamless 360° nebula, through Fulldome Master — ready for a planetarium dome."]))

# ------------------------------------------------------------------------------------------------ 11
ch("Expression language", "The formula language for Expression modifiers.",
   P("Expressions are small formulas evaluated every frame by Vektur VJ's built-in interpreter. The result is clamped to 0–1, then shaped by the modifier's Output settings."),
   T(["Variables", ""],
     ["low, mid, high, level", "Audio energy 0–1"], ["kick (or beat), onset", "Beat pulse; detected-kick pulse"], ["lfo", "One sine cycle per bar"],
     ["pitch", "Tracked pitch 0–1"], ["phase, bar", "Position in the beat / bar, 0–1"], ["beats, bars", "Beats / bars since start"],
     ["bpm, time, pi", "Tempo, seconds, π"]),
   T(["Functions", ""],
     ["sin cos tan abs floor ceil fract sqrt exp log sign", "One argument"], ["min max pow mod step", "Two arguments"],
     ["clamp(x, a, b) mix(a, b, t) smoothstep(a, b, x)", "Three arguments"],
     ["noise(x) rand(x)", "Smooth noise / random 0–1"], ["tri(x) saw(x) sq(x)", "Triangle, saw, square waves with period 1"]),
   P("Operators: `+ - * / % ^` (power), comparisons `< > <= >= == !=` (1 or 0), `&& || !`, and `condition ? a : b`."),
   H("Examples"),
   C("""
low * 2                          // twice as sensitive to bass
tri(beats / 2)                   // up and down over 2 beats
phase < 0.25 ? 1 : 0             // on for the first quarter of every beat
mix(low, high, saw(bars))        // sweeps from bass to treble each bar
smoothstep(0.3, 0.8, level) * kick
noise(time * 2) * (1 - bar)      // wandering, fading out across the bar
"""))

# ------------------------------------------------------------------------------------------------ 12
ch("Node patches", "Routing sources and effects through a graph.",
   P("Sources → **Patch (node routing)** creates a clip that contains a node graph. **Edit nodes** opens the patch editor under the monitors."),
   T(["Node", "Inputs", "What it does"],
     ["Source", "–", "Any generator or code source."], ["Effect", "1", "Any effect or code effect."],
     ["Mix", "A, B", "Blends B over A with a blend mode and Mix amount."],
     ["Feedback", "1", "Outputs its input from the previous frame, faded by Fade. The only way to make a loop."],
     ["Layer input", "–", "Another layer's output this frame (use a layer below this one)."], ["Out", "1", "What the clip shows."]),
   H("Connecting"),
   L("Tap a node's **output** (dot on the right), then an **input** (dot on the left).",
     "Tap a connected input to unplug it. Drag nodes by their title.",
     "Loops are only allowed through a Feedback node — the editor tells you if a connection would make an illegal loop.",
     "Select a node to edit its parameters; they also appear in the inspector with ~ modulation and MIDI learn."),
   H("Example: kaleidoscopic feedback"),
   P("The starter patch: Tunnel → Kaleidoscope → Mix (Add) → Out, with the Mix output fed into a Feedback node whose output goes back into the Mix's B input. "
     "Raise the Feedback **Fade** for longer trails; modulate it with a Beat envelope for trails that bloom on the beat."))

# ------------------------------------------------------------------------------------------------ 12b
ch("Recording your performance", "Saving the output and its sound as a video.",
   L("Tap **● REC** in the top bar. The button turns red and counts the time. Tap it again to stop.",
     "The recording is the Output picture at the output resolution (Master tab) together with what you hear: the track, the demo beat or an audio file — or the microphone when that is the input. With no audio input on, the picture is recorded on its own.",
     "When it finishes, the share sheet opens: **Save Video** puts it in Photos, **Save to Files** or AirDrop sends it anywhere. Recordings are also kept in the app's Recordings folder.",
     "Everything you do while recording is captured: scene changes, transitions, effects, MIDI and macros. Arrange a song with sections and ▶ the track, and the finished music video records itself."),
   H("Recording inside a DAW (AUv3)"),
   L("In the plug-in, **● REC** records the Output picture with the sound of the channel Vektur VJ sits on: the track's audio as it leaves the plug-in, plus Vektur Spectra and Vektur Pulse if they are playing.",
     "To get the **whole song** as the soundtrack, put Vektur VJ on the master bus (or on a bus that every track is sent to). Layers can still follow single channels through **Vektur VJ Send** — the soundtrack is simply the channel Vektur VJ itself is on.",
     "Press ▶ in the host, then ● REC (or the other way round). Stop with ■; the share sheet opens as in the app. Plug-in recordings are kept in the shared Recordings folder.",
     "Keep the plug-in window open while recording: the picture is drawn only while it is on screen."))

# ------------------------------------------------------------------------------------------------ 13
ch("Vektur Spectra: the built-in synth", "A playable subtractive synthesiser that drives the visuals.",
   P("**Vektur Spectra** is a full subtractive synthesiser built into Vektur VJ. Its sound plays through your speakers (or the host, in the plug-in) "
     "and goes straight into the same analysis as every other audio source, so every audio-reactive visual — bass, mids, highs, level, beat, pitch, "
     "custom modifiers — responds to what you play. Tap **Synth** in the left rail. The panel opens docked at the bottom so the output and grid stay visible; "
     "drag it up (or tap **Expand**) for full screen."),
   H("Presets"),
   L("Tap **Presets** at the top of the panel. **Factory** holds 64 sounds — " + 'Temple Sub, Rubber Acid, Reese Grinder, Velvet Pad, Glass Choir, Nebula Strings, Solar Lead, Sync Screamer, Square Hero, Crystal Pluck, Kalimba Drops, Pyramid Arp, Electric Tines, Dusty Organ, Stargate Drone, Cymatic Sweep, Wobble Monolith, Sub Quake, Dark Matter Pad, Shimmer Keys, Analog Brass, Lo-Fi Rhodes, Hoover Rave, Hollow Flute, Chiptune Pulse, Pluto Bell, Metallic Rain, Comb Harp, Ice Arp, Tidal Drone, Laser Zap, Riser Storm, and the drum & bass set: Neuro Talker, Reese Cathedral, Yoi Machine, Jump-Up Bouncer, FM Growl Engine, Diode Monster, Liquid Roller Sub, Wasp Neuro, Hollow Stab, Amen Laser Bass, Halftime Grit, Robot Throat — plus 20 more leads, pads, keys, arps and FX' + " — tap one to load it.",
     "**Yours** has 16 slots, saved with the set (so they travel with the set file). Tap an empty slot to save the current sound there and name it. Select one of yours to save over it, rename, delete or export it.",
     "**Export** writes the selected preset to a file (.spectra.json); **Export all yours** writes all your slots to one file. **Import…** reads such a file into your empty slots.",
     "Loading a preset never changes the MIDI channel you play on. The button shows the name of the last preset you loaded."),
   H("Playing it"),
   L("Tap **ON** (or just touch a key — that switches it on). The meter and voice count show what is sounding.",
     "The keyboard plays with several fingers at once. **Oct − / Oct +** move it; **Vel** sets how hard notes play.",
     "**Hold** latches notes: tap a key to start it, tap it again to stop it. **Sustain** works like a sustain pedal.",
     "**Bend** is a pitch-bend strip that springs back to the centre; **Mod** is a mod wheel (it adds vibrato — set the depth with **Wheel vibrato**).",
     "**MIDI keyboards**: while the synth is on, note-ons and note-offs on its MIDI channel (Voices → MIDI channel; 0 = all) play the synth instead of "
     "launching clips. Pitch bend, mod wheel, sustain pedal and all-notes-off reach it too, and still pass on to anything you mapped with MIDI Learn. "
     "With the synth off, MIDI works exactly as before.",
     "**Panic** stops every note at once. **Init** goes back to the default sound.",
     "The panel has five tabs: **Sound** (oscillators, mixer, filter, envelopes), **Modulation** (LFOs and the Mod matrix), **Perform** (XY pad, morph pad, arpeggiator, voices and macros), **Effects** (chorus, phaser, delay, reverb) and **Visual link** (what the synth and the audio do to the visuals). The keyboard stays at the bottom on every tab.",
     "Every synth slider can be mapped with **MIDI Learn** or assigned to a **macro**, like any other control."),
   H("The sound"),
   T(["Section", "Controls"],
     ["Osc 1 / Osc 2", "**Wave**: saw, square, pulse, triangle, sine, or **Morph** (sine → triangle → saw → square → narrow pulse, swept by **Morph**). **Octave**, **Semitone**, **Fine** (cents), **Phase**, **Level**, **Pan**, **Pulse width** and **PWM** (pulse-width modulation). Osc 2 adds **Hard sync** to Osc 1."],
     ["Oscillators", "**Phase**: free running, or reset on every note (for punchy, identical attacks). **PWM rate**. **Unison** stacks up to 7 copies of each oscillator, **Detune** spreads their pitch and **Spread** spreads them across the stereo field."],
     ["Sub", "A clean sub oscillator one or two octaves below Osc 1: sine, triangle or square, with level, phase and pan."],
     ["Noise", "White, pink, digital (sample-and-hold) or metallic. **Colour** darkens (−) or brightens (+), **Width** spreads it in stereo, **Route** sends it through the filter or around it."],
     ["Mixer", "**Ring mod** (Osc 1 × Osc 2) with its own pan, **Saturation** on the mix, and the overall **Synth level**."],
     ["Filter", "**Type**: LP 12 / 24 / 36, HP 12 / 24, BP 12 / 24, Notch, Comb, Ladder, SEM and Acid. **Cutoff**, **Resonance**, **Drive** (before the filter), **Saturation**, **Env amount** (the filter envelope, positive or negative), **Key track**, **Velocity**, **SEM mode** (SEM type: low-pass → notch → high-pass), **Stereo** (left and right cutoffs apart) and **Quality** (2× processing for Ladder and Acid)."],
     ["Envelopes", "Amp, Filter and Mod envelopes: **Attack**, **Decay**, **Sustain**, **Release** and **Curve** (linear → exponential), drawn live as you change them. Amp and Filter have **Velocity**. The Mod envelope can **Loop** and be sent to one **Destination** (pitch, Osc 2 pitch, cutoff, resonance, morph 1 or 2, pulse width, noise level, sync sweep or pan) by **Amount**."],
     ["Voices", "**Mode**: Poly, Mono (falls back to held notes), Legato (no envelope restart on overlapping notes) or Drone (a note holds until you play it again). **Polyphony** up to 16, **Note priority** (last, low, high) for mono, **Retrigger** from the current level or from zero, **Glide** time and mode (always, or legato only), **Bend range**, **Wheel vibrato**, **Velocity curve** and **MIDI channel**."]),
   H("Modulation tab"),
   P("Three **LFOs** and an 8-slot **Mod matrix** make sounds move. Each LFO card shows its shape with a dot running at its real speed."),
   T(["Control", "What it does"],
     ["LFO Wave", "Sine, triangle, saw up, saw down, square, pulse, **sample & hold** (a new random step each cycle), **smooth random** (glides between random values), **random** (random steps at a wandering speed) and **chaos** (an evolving pattern that never quite repeats)."],
     ["Rate / Tempo sync / Division", "Free speed from 0.01 Hz (slow sweeps) to 40 Hz, or locked to the tempo from 4 bars down to 1/32, with dotted and triplet values. Synced LFOs follow the app's tempo and beat (and the host's in the plug-in)."],
     ["Phase, Fade in, Retrigger", "**Phase** shifts where the cycle starts. **Fade in** brings the LFO in gradually after each note (delayed vibrato). **Retrigger**: free running (every note shares one cycle — synced LFOs stay on the beat) or restart on each note."],
     ["Polarity", "Bipolar swings both ways around the setting; Unipolar only adds."],
     ["Destination / Amount", "A quick route for each LFO without using a matrix slot."],
     ["Mod matrix", "Each slot: **Source** → **Destination**, **Amount** (−1…+1; negative turns it upside down) and **Curve** (linear, exponential, logarithmic, S-curve). Several slots can share a destination; they add up."]),
   P("**Sources**: the three LFOs, the amp / filter / mod envelopes, velocity, note (keyboard position), aftertouch (channel or polyphonic), mod wheel, pitch bend, "
     "the four synth macros, XY pad X and Y, a random value per note, CC 2 (breath), CC 11 (expression), CC 74, and the app's **audio analysis** — level, bass, mid, high and "
     "transients of whatever is playing (the synth included, or the mic, a track or the host)."),
   P("**Destinations**: pitch (both oscillators, either one, fine tune, sync sweep), oscillator levels and mix, morph 1 / 2 / both, pulse width, sub, noise and ring-mod levels, "
     "cutoff, resonance, filter drive, filter stereo, pan, stereo width, unison detune, amp level (tremolo) and the three LFO rates."),
   P("All modulation is smoothed over about a millisecond and applied sample by sample, so square LFOs and sudden jumps don't click."),
   H("Perform tab"),
   L("**XY pad**: drag to move two destinations at once — by default X opens the filter and Y morphs both oscillators. The centre is \"no change\"; double-tap to return there. "
     "Pick each axis's destination and amount below the pad; X and Y are also sources in the Mod matrix.",
     "**Macros**: four performance faders — **Morph** (oscillator shapes, mix and pulse width), **Space** (stereo width, unison detune, filter stereo), "
     "**Energy** (drive, cutoff, resonance) and **Movement** (all three LFO speeds). Each moves up to three targets you choose, with its own amount; they are also Mod matrix sources.",
     "Map the pad and the macros to MIDI knobs with MIDI Learn, or to the app's own macros. In the plug-in, **Synth XY X / Y** and the four synth macros are automatable host parameters, so you can record pad moves as automation.",
     "**Morph pad (A/B/C/D)**: four stored sounds sit in the corners — A top-left, B top-right, C bottom-left, D bottom-right. Shape a sound and tap **Store** next to a corner; do the same for the others, "
     "then switch **Morph** on and drag the dot between them. Smooth controls (cutoff, levels, envelope times, effect amounts…) glide between the corners; switches and choices (waveforms, filter type) take the nearest corner. "
     "An empty corner follows the current sound. While Morph is on you hear the blend rather than the panel's sliders: **Recall** makes a corner the current sound so you can edit it and Store it again. "
     "Voices, MIDI channel, the arpeggiator, the XY pad and the macro faders are never morphed. The corners are saved with the set; the pad position is a MIDI Learn target, a host parameter in the plug-in (**Synth Morph X / Y**) and a Visual link signal.",
     "**Arpeggiator**: hold a chord and it plays the notes as a pattern in time with the set's tempo (or the host's in the plug-in). "
     "**Pattern** Up, Down, Up / Down, Down / Up, As played, Random or Chord; **Octaves** 1–4; **Rate** from 4 bars to 1/32 (dotted and triplet values included); **Gate** (note length; full gate ties into the next step); "
     "**Swing**; **Repeats** (each note 1–4 times); **Velocity** as played, fixed or an accent on every fourth step; and **Latch**, which keeps the pattern going after you let go until you play a new chord. "
     "The first note plays as soon as you press; the rest follow the beat grid. Each step is a new note, so the note-on pulse in Visual link fires on every step.",
     "**Voices** (mode, polyphony, glide and the rest) is on this tab too."),
   H("Effects tab"),
   P("Four effects run after the voices, in this order: **Chorus** (mix, rate, depth) → **Phaser** (mix, rate, depth, feedback) → **Delay** (mix, feedback, tone, ping-pong, and either a tempo-synced division or a free time up to 2 s) → **Reverb** (mix, size, damping, width). "
     "All are off (mix 0) on a new sound. Delay and reverb tails ring on after you let go, and Panic stops them. The effects are part of the sound, so the morph pad blends them too."),
   H("Visual link tab"),
   P("The synth plays the visuals as well as the sound. Its live signals — amp, filter and mod envelopes, the three LFOs, note pitch, velocity, keys held, "
     "a pulse on every note-on and note-off, filter cutoff, resonance, oscillator morph, its own output level, how many voices are sounding, the XY pad and the four macros — "
     "can move any visual control, alongside the audio analysis (bass, mid, high, level, beat, transient, pitch, and two new ones: **Brightness**, the spectral centroid, and **Change**, the spectral flux)."),
   L("**Linked presets**: eight factory presets, each a sound and its visual routes made to play together — Acid Mandala, Stargate Pad, Chladni Bells, Hyperspace Lead, "
     "Alien Choir Drone, Pyramid Pluck, Tesseract Bass and Nebula Keys. **Load** sets the synth's sound and the routes (and switches the synth on); **+ Visual** also puts the paired factory visual "
     "into the selected clip slot. **Save current…** keeps your own sound and routes as a linked preset in the set, under **Yours**.",
     "**Visual routes**: eight slots, each *signal → visual target → amount*. A target is a kind of control — Scale / size, Rotation, Complexity, Colour, Glow / impact, Distortion, "
     "Particle density, Camera movement, Vertical position, Visual morph, Animation speed, Line thickness — and moves every playing clip and effect control of that kind "
     "(Scale moves Scale, Size, Zoom and Radius, for example). Five targets are master controls: **hue shift**, **saturation**, **brightness**, the **crossfader** and **master speed** (how fast every clip runs). "
     "A negative amount turns the response upside down.",
     "**Starter routes** fills the slots with a balanced set: Bass → Scale, Transient → Glow, Cutoff → Colour, Resonance → Complexity, High → Particles, Note → Vertical position, LFO 1 → Camera, Amp envelope → Morph. **Clear** empties them.",
     "Routes add on top of your settings while they play and are never written into your clips, so clearing a route puts everything back exactly as it was. The routes are saved with the set.",
     "**Live signals** shows every signal moving in real time, so you can see what a route will do before you add it.",
     "**One control at a time**: while the synth is on, every parameter's **~** button also cycles through the synth signals (AENV, CUT, NOTE, N.ON and so on), after the audio sources. "
     "The audio sources now include **BRITE** (brightness) and **FLUX** (change) too, with or without the synth.",
     "Because the synth's sound is also mixed into the audio the app analyses, audio-reactive clips respond to the synth even with no routes set."),
   H("Filter types"),
   L("**LP / HP / BP / Notch**: clean, stable state-variable filters with strong, musical resonance.",
     "**Ladder**: a warm four-pole design with saturation inside the loop; it self-oscillates (rings on its own as a sine) near full resonance.",
     "**Acid**: a three-pole squelch with a bass-keeping feedback loop — it screams at high resonance without losing the low end.",
     "**SEM**: a two-pole multimode filter you can sweep from low-pass through notch to high-pass with **SEM mode**.",
     "**Comb**: a tuned delay — metallic, pitched and resonant; set the pitch with Cutoff."),
   H("Built for live use"),
   L("Every continuous control is smoothed, so moving sliders, MIDI knobs or macros never clicks; stolen voices fade out over a millisecond.",
     "Oscillators are band-limited (much less aliasing on high saw and square notes and on hard sync), a DC blocker and a soft limiter keep the output clean and below clipping, and the filters can't run away.",
     "The synth costs almost nothing when it is off or silent.",
     "Its settings are saved in the set, so loading a set brings its sound back; in the plug-in they are saved inside the host project."),
   H("In the plug-in"),
   P("In AUM, Loopy Pro and other hosts, Vektur VJ receives MIDI from a MIDI track or keyboard routed to it. With the synth on, notes on its channel "
     "play it inside the plug-in and its sound is added to the channel's audio — so one Vektur VJ instance is both your synth and your visuals."))

ch("Vektur Pulse: the drum machine", "A 16-track drum synth and sampler with a step sequencer, played from pads, MIDI or patterns.",
   P("**Vektur Pulse** is a drum machine built into Vektur VJ: 16 tracks — each a synthesised drum or a sample — a 16-step sequencer with eight patterns, and performance pads you can play and record. "
     "The panel has three pages at the top: **SEQUENCER** (lanes and steps), **MPC** (16 pads, the sample editor and library — see the next chapter) and **FX** (effects and the touch strips). "
     "Both pages play the same 16 sounds: pad 1 is lane 1, and so on. "
     "It runs in the same audio engine as Vektur Spectra and follows the set's tempo (or the host's, in the plug-in), so it is always in time with the scenes. "
     "Everything it plays drives the visuals like any other audio, and each track is a Visual link signal of its own. Open it with **Drums** in the left rail; it docks at the bottom like the synth."),
   H("Playing it"),
   L("Tap **ON** at the top of the panel (or **PLAY**, which switches it on). **PLAY** starts on the next beat; **STOP** stops. Pattern 1 of a new set holds a simple groove to start from.",
     "**Pads** (the **PADS** tab): eight pads at a time, one per lane, in the lane's colour (**1–8 / 9–16** switches). Higher on a pad plays harder. They play instantly, whether or not the pattern is running. All 16 are on the MPC page.",
     "**MIDI**: notes on the drum channel (default 10; **MIDI CH** in Effects, or *any*) play the pads — 36 kick, 38 snare, 42 closed hat, 46 open hat, 39 clap, 45 tom for pads 1–6, then 37, 40, 41, 43, 44, 47, 48, 49, 50, 51 for pads 7–16 "
     "(FX page → **Pad notes**: **GM DRUMS**, or **CHROMATIC C1** for 36–51 in pad order, like an MPC). "
     "These notes play the drums instead of launching clips or playing the synth.",
     "**Recording**: light **REC** and play the pads (or a MIDI controller) while the pattern runs. Each hit is written to the nearest step of its track with the velocity you played, "
     "and it isn't played twice when the playhead reaches it a moment later."),
   H("Samples on tracks"),
   L("Touch and hold a lane's name, or its pad (right-click on a computer), then choose **Import sample (WAV or FLAC)…** — or tap **SAMPLE…** in SOUND.",
     "The track then plays the sample instead of its drum model, and the sample's name appears in place of Kick, Snare… on the track, the pad and the display.",
     "Tune and Bend pitch it; Decay fades it (all the way up = play to the end); Tone is a low-pass filter; Level, Pan, Bits, Rate, the sends and the step values all apply.",
     "Files up to 20 MB; the first 30 seconds are used, mixed to mono. Samples are saved inside the set (and inside exported kits), so they open on any device.",
     "To go back to the synthesised sound, choose **Remove sample** from the same menu, or tap one of the model buttons in SOUND. Loading a factory kit removes the samples too."),
   H("Presets"),
   L("Tap **PRESETS** at the top of the panel. A drum preset is a whole kit — every track's sound, the master, delay and reverb — with its eight patterns and chain.",
     "**Factory** holds 32 kits with grooves: " + 'Temple House, Warehouse Techno, Breakbeat Halo, Dusty Boom Bap, Trap Ritual, Liquid D&B, Dub Chamber, Neon Electro, Afro Shuffle, Dembow Heat, Lo-Fi Tape, Iron Foundry, Minimal Click, Downtempo Haze, Two-Step Garage, Cymatic Ritual, Disco Inferno, Synthwave Drive, Jungle Pressure, Footwork Frenzy, UK Drill Smoke, Hardstyle Fury, Amapiano Log, Jersey Bounce, Baile Groove, Halftime Dubstep, Psy Spiral, Trance Gate, Glitch Lattice, Motorik Highway, Gqom Shadow, Bossa Pulse' + ". Tap one to load it; most chain their main pattern with a variation (turn **CHAIN** off to loop pattern 1).",
     "**Yours** has 16 slots, saved with the set. Tap an empty slot to save the current kit and patterns there; select one of yours to save over it, rename, delete or export it.",
     "**Export** writes a .pulse.json file; **Import…** reads one into your empty slots. Loading a kit never changes the drum MIDI channel."),
   H("Sequencer"),
   L("Sixteen lanes, one per track, each in its own colour, shown eight at a time (**1–8 / 9–16** above the grid): tap a step to switch it on or off, or drag along the grid to paint steps on (or off, when the first step you touch was on). "
     "A step's dot grows with its velocity and fades with its chance; ticks under it show ratchets; a small white dot means it has a pitch or effects of its own. The outlined step is the playhead.",
     "**Per-step values**: hold a step (or turn **EDIT** on and tap it) to select it, then set its **Velocity**, **Pan**, **Pitch** (±12 semitones) and **Ratchet** "
     "(×1–×4: the step repeats that many times within its length, slightly softer each time) in the **STEP** tab.",
     "**Per-step effects and chance**: the STEP tab also has **Crush** (the step's own bit-crush, off to 2 bits, on top of the track's), **Delay** and **Reverb** "
     "(sends added to the track's sends, for that hit only) and **Chance** (the probability that the step plays each time round: 100% always; a step below 100% "
     "is drawn fainter, and its ratchets are skipped with it).",
     "**Length**: each track can be 1 to 16 steps long (− / +). Steps past the end are dimmed. Tracks of different lengths drift against each other for polyrhythms.",
     "**Division**: each track has its own timing — 1/4, 1/8, 1/16, 1/32, their triplets (1/4T, 1/8T, 1/16T, 1/32T) and dotted 1/8 and 1/16.",
     "**Lane tools** (**…** at the end of a lane): **Euclidean fill** spreads 2–8 hits as evenly as possible over the lane, **Shift left / right** moves the whole lane by one step, **Clear lane** empties it.",
     "**Swing** (FX & MIX tab) delays every second step.",
     ),
   H("Patterns and chains"),
   L("Eight patterns (**1–8**). Tap one to select it for editing; while playing, the new pattern starts at the end of the current one. A small dot marks patterns with notes.",
     "**BARS** sets how long the selected pattern is (1, 2 or 4 bars). Tracks loop inside it.",
     "With **CHAIN** off, the playing pattern loops on its own. With CHAIN on, the patterns play in the order of the chain, then start again: tap **+** to add the selected pattern to the end of the chain, **⌫** to remove the last one (up to 16 entries).",
     "**COPY / PASTE / CLEAR** work on the selected pattern."),
   H("Sound"),
   L("Tap a lane's name to edit its sound in the **SOUND** tab. Each track can be any of eight models: **Kick**, **Snare**, **Closed hat**, **Open hat**, **Clap**, **Tom**, **Rim** and **Bell**.",
     "**Tune** (±24 semitones), **Decay**, **Tone** (pitch sweep or brightness, depending on the model), **Snap** (click and noise), **Level**, **Pan**.",
     "**Bits** (16 = clean, down to 2) and **Rate** (sample-rate reduction from 48 kHz down to 500 Hz; all the way up is off at any audio engine sample rate, 96 kHz included) crush the track on its own.",
     "**Delay** and **Reverb** send the track to the kit's delay and reverb, by its own amount.",
     "**Bend** and **Bend rate**: Bend moves the track's pitch up or down by up to an octave, centred at no bend (double-tap to recentre). "
     "With Bend rate at 0 Hz the bend holds; turn it up and the pitch swings up and down by the Bend amount at that rate (up to 20 Hz), starting from no bend on every hit.",
     "**M** mutes and **S** solos a lane. **Hat choke**: the closed hat (track 3) cuts the open hat (track 4) off."),
   H("Effects and mix (FX & MIX tab)"),
   L("**Delay**: time in note values at the tempo (triplet and dotted values included), **Feedback**, **Delay tone** (darker repeats) and **Ping-pong**.",
     "**Reverb**: **Size** and **Damping**.",
     "**Warmth** saturates the whole kit for weight and glue; **Level** sets its volume. A limiter keeps it from clipping."),
   H("Visuals, saving and performance"),
   L("Every drum track is a Visual link signal and a choice on every parameter's **~** button (**Drums → Pad 1–16**, shown as **DR1–DR16**, plus **DRLV** for the kit's level): "
     "for example, the kick can pulse a shape's scale and the snare can flash the glow.",
     "Every drum slider can be mapped with MIDI Learn or the app's macros. Patterns, chains and sounds are saved with the set.",
     "The drums run in the synth's audio engine: no extra audio processing while they are off, almost none while they are stopped. While a pattern plays, only the playhead, pad lights and readout redraw, so the visuals keep their frame rate."),
)

ch("MPC pads, samples and touch strips", "Sixteen pads with a sampler, a sample library, GENERATE, slicing, clip triggers, MIDI and performance effects.",
   P("Open **Drums** in the left rail and tap **MPC** at the top. The page shows the selected pad's sample at the top, the 16 pads below it "
     "(MPC layout: pads 1–4 along the bottom, 13–16 along the top) and the pad's settings beside them. The pads play the same 16 sounds as the sequencer's lanes, "
     "so anything you set here plays in your patterns too, and the sequencer and the MPC page are never on screen at the same time."),
   H("Playing and recording the pads"),
   L("Tap a pad to play it; higher on the pad plays harder. Several pads can be played at once with several fingers. A pad lights while it sounds.",
     "**Recording**: light **REC** (at the top of the panel), start the pattern with **PLAY** and play the pads: every hit, on up to 16 pads at once or in any order, is written into the "
     "selected pattern at the nearest step, with its velocity. Switch to SEQUENCER to see and edit what you recorded.",
     "**MIDI in**: a MIDI controller, a DAW's MIDI track or hardware plays the pads on the drum channel (FX page → **MIDI CH**). Notes follow **Pad notes**: GM drums or chromatic C1 (36–51). "
     "In the plug-in, route MIDI to Vektur VJ in your host; in the app, any connected device works — USB, Bluetooth (Settings → **Bluetooth MIDI**), network sessions and other apps.",
     "**MIDI out**: switch on **MIDI OUT** (FX page) and every pad hit and every sequencer step is sent as a MIDI note on the **OUT CH** channel, to play another instrument or record into a DAW. "
     "In the app it appears as **Vektur VJ Pads** for other apps and goes to every connected MIDI device; in the plug-in it goes to the host as **Vektur VJ Pads**. "
     "Pads played from MIDI in are not sent back out, so nothing loops."),
   H("Giving a pad a sample"),
   L("**Library…** opens the sample library (below). **Import…** opens a single sound file: WAV, AIFF, FLAC, MP3, M4A or CAF (up to 20 MB; the first 30 seconds are used, mixed to mono). "
     "**Generate…** makes a new sound (see GENERATE). Touch and hold a pad for the same choices.",
     "**Remove sample** goes back to the pad's drum model (Kick, Snare… — chosen with the model buttons when no sample is loaded).",
     "Samples are stored inside the set, so a set always opens with its sounds on any device. The pad shows the sample's name; **✂︎** means it plays only part of it."),
   H("The sample editor"),
   L("The waveform shows the selected pad's sample. Drag **S** (start) and **E** (end) to choose the part that plays; outside it is darkened. A line shows where it is playing.",
     "**Play**: **One shot** plays start → end however briefly you tap. **Loop** repeats it while the pad is held (a sequencer step holds it for the step's length). "
     "**Ping-pong** plays it forwards and backwards while held. **Hold** plays once but stops when you let go. **Reverse** plays it backwards.",
     "**Envelope (ADSR)**: **Attack** fades it in, **Decay** falls to the **Sustain** level, and **Release** fades it out after you let go (loop, ping-pong and hold).",
     "**Sound**: **Tune** (±24 semitones) and **Fine** (±100 cents) pitch it; **Level**, **Pan**; **Tone** is a low-pass filter; **Drum decay** fades a one shot (all the way up = to the end).",
     "**Mute group**: pads in the same group cut each other off (an open and a closed hat, say). **Effects**: delay and reverb sends, **Bits** and **Rate** (crush).",
     "**Normalise** raises the sample so its loudest point is just below full scale. **Crop to start…end** keeps only the chosen part. Both make a new copy, so other pads using the original keep it."),
   H("Transients and slicing a break"),
   L("Load a drum break (or any rhythmic loop) on a pad and tap **Detect hits**: markers appear on each hit (up to 16). **Sensitivity** higher finds more, lower only the strongest.",
     "In the waveform, **drag** a marker to move it, **double-tap** to add one, **touch and hold** a marker to delete it. **Clear markers** removes them all.",
     "**Slice to pads →** then puts each part (from one marker to the next) on its own pad, starting at the pad you choose, as a one shot. "
     "The slices share the one sample, so a 16-slice break costs no more space than the break itself. Play the pads to rearrange the beat, or record a new pattern from them."),
   H("The sample library"),
   L("The library keeps sounds in **banks** (folders), shared between the app and the plug-in. Tap a bank to open it, tap a sound to put it on the selected pad (it plays at once).",
     "**Import** (top right) adds sound files, or whole folders: each folder becomes a bank of its own. Touch and hold a bank to import straight into it. **New bank** makes an empty one.",
     "**In this set** lists the sounds already in the set; **Generated** holds sounds you saved from GENERATE. Swipe a sound to delete it from the library (pads that use it keep their copy). Search finds a sound by name."),
   H("GENERATE: new sounds from a description"),
   L("**Generate…** (on the MPC page, or a pad's menu) makes a sound on the iPad with Vektur Vortex's sound designer: type what you want — *punchy kick*, *glass shatter*, *laser zap*, "
     "*808 sub drop* — or pick a **Sound type** (drums, impacts, foley, water, vehicles, animals, voices, sci-fi and synth sounds).",
     "Set the **Length**, **Brightness**, **Attack**, **Decay**, **Pitch**, **Variation**, reverb and **Reverse**, choose the **Pad**, and tap **GENERATE**: the sound goes straight onto the pad and plays. "
     "**AGAIN** makes a variation (a new seed); **Save to library** keeps it in the Generated bank. The same description and seed always give the same sound.",
     "Everything is synthesised from oscillators, noise, filters and resonators: no recordings, no network and no AI model."),
   H("Pads and the visuals: up to 16 clips per pad"),
   L("**Drag a clip** from the grid onto a pad (the drum window floats over the grid, so both are in reach): it joins the pad's list. A pad holds up to 16 clips; a small badge shows how many. "
     "The pad's **VISUALS** section lists them (tap one to remove it), and **Add the selected clip** adds the clip selected in the grid.",
     "**Which clip** a hit plays: **In order** (the next one each time, round and round), **Random**, **Shuffle** (random, but every clip plays once before any repeats), "
     "**By velocity** (soft hits play the first clips, hard hits the last), **All at once** (every clip, each on its own layer), or ignore the list and use **Random of a layer** / **Next of a layer**.",
     "**How it plays**: **Launch** starts the clip from the beginning; **One shot** stops it again when the pad's sound ends; **Hold** plays it while you hold the pad on screen; **Off** leaves the visuals alone.",
     "Hits from MIDI and the sequencer launch clips too, so a recorded drum pattern can play the visuals.",
     "Every pad is also a modulation source: **Drums → Pad 1–16** in any **~** menu."),
   H("The drum window"),
   L("The drum machine opens as a large floating window over the interface. Drag the bar at its top to move it anywhere; drag the round handle at its bottom-right corner to make it wider, narrower, taller or shorter. "
     "It remembers its place and size. The interface behind keeps working, so you can drag clips onto pads and watch the output while you play."),
   H("Touch strips"),
   L("Three strips run along the bottom of the drum machine, on every page. Slide a finger along a strip to play its effects; let go and the sound returns to normal.",
     "On the **FX** page, tick any of seven effects for each strip: **Stutter** (repeats the beat from the moment you touch: further right, shorter repeats, 1 beat down to 1/8), "
     "**Delay** and **Reverb** (throw the drums into the delay or reverb), **Filter** (left of centre a low-pass that closes as you go left, right of centre a high-pass), "
     "**Pitch** (−12 to +12 semitones, centre = none), **Gate** (chops the sound in time, faster to the right) and **Bit crush** (fewer bits and a lower rate to the right). "
     "A strip can play several at once — stutter and filter, say. They work on the drum machine and the pads.",
     "**Strips move visuals too**: choose **Touch strip 1–3** from any **~** menu (on any clip, effect or layer slider that has one). The parameter follows the strip while you touch it and rests at its own value when you let go — "
     "so one finger can filter the drums and sweep a visual at the same time."),
   H("The FX page"),
   L("**Touch strips**: the effects each strip plays. **Drum & pad effects**: mix, delay, reverb, hat choke, the MIDI channel, **Pad notes** and **MIDI out**. "
     "**Sends per pad**: every pad's delay and reverb sends side by side."),
)

ch("MIDI, OSC, macros and keyboard", "Hands-on control and automation.",
   H("MIDI input"),
   P("Settings → MIDI → **Enable MIDI Input** listens to every connected MIDI device, network session and virtual port (on by default in the iPad app; in a browser it asks for MIDI permission). "
     "Switch it off to ignore MIDI completely — any note that was sounding is stopped. In a plug-in, MIDI comes from the host."),
   H("MIDI learn"),
   P("Settings → MIDI → **Start MIDI Learn**, tap a slider, knob, clip or scene header, then move a knob, fader or pad. CC values span the control's range; notes trigger. "
     "Synth and drum knobs can be learned too. **Enable MIDI Learn** off hides the learn button, so a stray tap can't remap anything during a show; your mappings keep working."),
   H("Synth and drum MIDI"),
   T(["MIDI", "Does"],
     ["Notes on the synth channel (default 1)", "Play Vektur Spectra (instead of launching clips) while the synth is on"],
     ["Pitch bend · CC 1 · CC 64", "Synth pitch bend · mod wheel · sustain pedal"],
     ["CC 2 · CC 11 · CC 74", "Breath, expression and CC 74: sources in the synth's mod matrix"],
     ["CC 120 · CC 123", "All sound off · all notes off"],
     ["Notes 36 · 38 · 42 · 46 · 39 · 45 on the drum channel (default 10)", "Drum tracks 1–6"],
     ["MIDI clock", "Tempo sync, with start and stop (Settings → Tempo sync)"]),
   H("Parameter & MIDI CC list"),
   P("Settings → MIDI → **Parameter & MIDI CC list** shows the whole MIDI implementation, your MIDI Learn mappings (remove any with ×) and every synth and drum parameter "
     "with its range and the MIDI control mapped to it. Search it by name, parameter or CC, and **Export list (CSV)** to print it or keep it with your controller notes."),
   H("Macros"),
   P("Master tab → **Macros**: 16 sliders. Tap **Set** beside a macro, then touch any slider in the app: the macro now drives it. Hold Set to clear. "
     "Macros can be MIDI-learned too, and in the AUv3 plug-in they are host-automatable parameters (Macro 1–16)."),
   H("MIDI trigger template (performing from a DAW)"),
   P("Settings → MIDI → **Load trigger template** maps a complete layout in one tap, so MIDI clips in a host or DAW can play the whole show: "
     "arrange the song, put notes and CC automation on a MIDI track sent to Vektur VJ, and the visuals follow. Your other mappings are kept."),
   T(["MIDI (channel 1 unless noted)", "Does"],
     ["Notes 36–67 (C1–G3)", "Scenes 1–32"],
     ["Channels 2–16, notes 36–67", "Clips 1–32 of layers 1–15 (channel 2 = layer 1; layer 16 by MIDI Learn)"],
     ["Channels 2–16, note 35 (B0)", "Stops that layer"],
     ["Program Change n", "Scene n + 1"],
     ["CC 20–27", "Layer 1–8 opacity"],
     ["CC 28 / 29", "Crossfader / master"],
     ["CC 30 / 31 / 110", "Master speed / hue shift / saturation"],
     ["CC 102–109", "Layer 1–8 speed"],
     ["CC 111 / 112", "Scenes play-stop / track play-pause (values ≥ 64)"],
     ["CC 70–85", "Macros 1–16"]),
   H("OSC (iPad app, Settings → OSC)"),
   T(["Address", "Value"],
     ["/vj/xf, /vj/master, /vj/bpm", "0–1, 0–1, BPM"], ["/vj/tap", "Tap tempo"], ["/vj/scene/<n>", "Trigger (or jump to) scene n"],
     ["/vj/clip/<layer>/<slot>", "Trigger a clip"], ["/vj/layer/<n>/opacity", "0–1"], ["/vj/play, /vj/loop, /vj/track", "Scenes play/stop, loop, track play"],
     ["/vj/path/<path>", "Any parameter path, 0–1 (e.g. macro:0, L1.C2.p.Hue)"]),
   H("Keyboard"),
   T(["Key", "Action"], ["1–9", "Trigger scene"], ["P / L / T", "Scenes play/stop, loop, track play"], ["Space", "Tap tempo"],
     ["Arrows / Return", "Move selection / play selected"], ["F", "Freeze"], ["hold B / hold S", "Blackout / strobe"], ["Delete", "Clear slot"]))

# ------------------------------------------------------------------------------------------------ 14
ch("Using Vektur VJ as an AUv3 plug-in", "Visuals driven by other apps' audio.",
   L("In AUM, Loopy Pro, Cubasis, Logic Pro for iPad or any AUv3 host, insert **Dream Music Temple: Vektur VJ** as an audio effect on a channel, bus or send.",
     "Audio passes through unchanged (Audio Level can lower it; with **Vektur Spectra** on, the synth is added to it) and drives every audio-reactive parameter — including audio from other AUv3 instruments and effects.",
     "The full interface runs in the plug-in window. Set SYNC to HOST to follow the host's tempo and song position.",
     "Automatable parameters: Crossfader, Master, Scene (0–32), Blackout, Strobe, Audio Level, Master Speed, Hue Shift, Saturation, Layer 1–8 opacity, Layer 1–8 speed, Layer 1–8 effects on/off, Macro 1–16, and the built-in synth's XY X / Y and its Morph, Space, Energy and Movement macros. Draw envelopes for them in the host to change speed, layer intensity and colour in time with the song.",
     "MIDI from the host reaches the plug-in too, so the trigger template (Settings → MIDI) works from a MIDI track in the host.",
     "Your set is saved inside the host project.",
     "**Bridge**: running plug-ins also share their analysis with the standalone app — choose Audio input → Vektur VJ plug-in to perform full-screen on a projector while the music runs in your host."),
   H("One channel per layer: Vektur VJ Send"),
   P("Vektur VJ comes with a small companion plug-in, **Vektur VJ Send**, installed with the app. It lets each layer react to a different channel of your host — "
     "drums on layer 1, bass on layer 2, vocals on layer 3 and so on, up to eight channels — while Vektur VJ itself sits on only one of them."),
   L("Insert **Dream Music Temple: Vektur VJ** as an effect on one channel (for example the drums). Its layers react to that channel, as before.",
     "On each other channel you want to use, insert **Dream Music Temple: Vektur VJ Send** as an effect. A new Send picks the lowest free number (1–8); tap another number on its screen to change it. Its meter shows the channel's level.",
     "In Vektur VJ, select a layer and open its **Layer** tab. Under **Audio from**, choose **This channel** (Vektur VJ's own input) or **Send 1–8**. A dot (●) marks the Sends that are playing, and a small **S1–S8** tag on the layer strip shows the layer's Send, lit while it plays.",
     "Everything on that layer — its source, its transition, its effects and every ~ modulation from Level, Bass, Mid, High, Transient, Pitch or the spectrum — then follows that channel. Tempo, beat and phase stay the set's own, so all layers keep one clock.",
     "The Send passes its channel's audio through unchanged and adds no latency. If a Send is removed, bypassed or stopped, the layers that follow it go still within a moment.",
     "Give each Send its own number: if two Sends use the same number, the Send's screen warns you.",
     "Each Send's number is saved with the host project, and each layer's **Audio from** choice is saved with the set.",
     "Works in any host that loads AUv3 audio effects on its channels: AUM, GarageBand, Cubasis, Loopy Pro, Logic Pro for iPad and others. The standalone Vektur VJ app can listen to Sends as well while the host runs on the same iPad.",
     "Only the Send numbers that a layer listens to are analysed, so unused Sends cost Vektur VJ nothing."),
   P("**Example in GarageBand or AUM**: Vektur VJ on the drum track (layer 1 = This channel, with a strobe tied to Transient); a Send set to 2 on the bass track and layer 2 = Send 2 "
     "(a landscape whose Height follows Bass); a Send set to 3 on the vocal track and layer 3 = Send 3 (text whose Glow follows Level)."))

# ------------------------------------------------------------------------------------------------ 14b
ch("Banks and your media library", "Importing, sorting, naming, exporting and sharing your material.",
   P("**Banks** (left rail) keep everything you build up over time, outside any one set: clips, video, images, GIFs, audio, shaders and code scripts. "
     "Open a bank to see its contents, filtered by **Clips, Video, Images & GIFs, Audio, Shaders, Code scripts** or **All**."),
   H("Two kinds of bank"),
   T(["Kind", "What it is"],
     ["VJ Artist banks", "Material by a VJ or visual artist. The built-in **DMT Cymatics** bank (presets, ISF examples, Code Lab sources and every modifier type) is read-only; artist packs you import as .vjbank files appear here too. You can mark any of your banks as a VJ Artist bank and give it an artist name."],
     ["User banks", "Your own. Create as many as you like (+ New bank…), name and rename them, and organise items between them."]),
   H("Importing files"),
   T(["Category", "Files"],
     ["Audio", "WAV, MP3, FLAC, AIFF, M4A — load one as the **track** (timeline, tempo detection, scene sync) or as the live audio input. A video item's menu also has **Use its audio as the track**."],
     ["Video", "MOV, MP4, M4V — becomes a video clip."],
     ["Images & GIFs", "JPEG, PNG, HEIC and animated GIF — GIFs play their animation on the clip clock (speed, reverse and scratching work)."],
     ["Shaders", ".fs and .isf (ISF), .glsl and .frag (Shadertoy-style GLSL) — added to the set and opened in Code Lab."],
     ["Banks", ".vjbank files — a whole bank, with its media, from another iPad."]),
   P("Use **Import files…** (in Banks or Files): pick any mix of files and each is sorted into its category automatically. Unsupported files are skipped "
     "and counted. On iPad you can also open .vjbank files straight from the Files app or AirDrop."),
   H("Using and organising items"),
   L("**Tap** an item to use it: clips and media load into the selected slot, audio loads as the track, shaders go into the set, modifiers into the set.",
     "**Hold** (or ⋯) an item: Use, Rename, Copy to bank, Move to bank, Delete from bank.",
     "Save clips from the grid: hold a clip → **Save to a bank…**. In a bank: **+ Add selected clip** and **+ Add shaders / modifiers from this set**.",
     "Hold a bank: Rename, make it a VJ Artist or user bank, **Export bank (.vjbank)**, Copy (factory bank) or Delete."),
   H("Exporting and sharing"),
   P("**Export bank** writes a single .vjbank file (a ZIP of bank.json plus the media files) to share by AirDrop, Files or email. Importing it on another "
     "iPad recreates the bank with all its media."))

# ------------------------------------------------------------------------------------------------ 15
ch("Output, performance and files", "Screens, resolution, saving and sharing.",
   L("**External display**: connect a projector or screen over USB-C / HDMI or AirPlay — the output appears there full-screen.",
     "**Floating output**: the ⧉ button on the Output monitor opens a movable, resizable output window over the interface: drag its title bar to move it, pull the corner to resize. **Full screen** (or double-tap the Output monitor) fills the screen with the output; tap to show the exit button.",
     "**Output window**: on iPad with Stage Manager or Split View, *Open in its own window* gives the output a separate window you can resize, place beside Vektur VJ or make full screen. The sound keeps playing whichever window shows the picture.",
     "**Output resolution** (Master tab or Settings): 960×540 up to 3840×2160, plus square 1024×1024, 2048×2048 and 4096×4096 for fulldome domemasters. Lower resolutions keep heavy shaders smooth on older iPads. The monitors letterbox any shape.",
     "**Advanced Output** (inspector tab): projection mapping with polygon slices — see the next chapter.",
     "**Files**: your set saves automatically. Export a composition to share it or back it up; import opens one. Code shaders, modifiers and macros travel inside the set. Media files stay on this device (in the app's Media library) and come back when you reopen the set.",
     "Performance tips: raymarched 3D generators and long effect chains cost the most; tap the fps readout on the Output monitor for the performance panel. If **memory** climbs past about 1 GB (or the plug-in closes inside a DAW), lower the output resolution: each active layer holds three full-resolution buffers, so 4K costs four times as much as 1080p."))

ch("Advanced Output: projection mapping", "Polygon slices for stages, screens and objects — straight from an SVG.",
   P("Advanced Output cuts the finished picture into **slices** and places each one where it belongs on the stage. Every slice has an **input** "
     "polygon (the part of the composition it shows) and an **output** polygon (where it lands). The external display, output windows and recordings "
     "all get the mapped picture."),
   H("Slices from an SVG — no manual slicing"),
   L("Draw your stage in any vector app at the output's proportions (for example 1920 × 1080): one closed shape per screen, LED wall, column or object.",
     "Inspector → **Advanced Output** → **Slices from SVG…** and choose the file. Every closed shape becomes a polygon slice, cut from and placed at the same "
     "spot, and mapping turns on. Curves are turned into polygons (up to 64 corners each).",
     "An SVG clip's **Make output slices** does the same from a drawing you are already using.",
     "Add slices by hand with **+ Quad**, **+ Triangle** or **+ Full frame**."),
   H("Editing"),
   L("**Edit output**: drag a corner of the selected slice on the Output monitor, or drag inside a slice to move it. The selected slice is yellow.",
     "**Edit input**: the Output monitor shows the composition (the projector keeps the mapped picture) and you drag what each slice takes from it.",
     "Per slice: **Enabled**, **Opacity**, **Move X / Y**, **Scale**, **Rotate**, and the input mode — **Cut from same place** (the part of the picture under "
     "the slice) or **Fit whole picture** (the whole composition squeezed into the slice). **Output = input** puts it back; **Duplicate**, **Up** (draw order) and **Delete**.",
     "**Whole map**: move, scale and rotate every slice together — handy when the projector is nudged.",
     "Overlapping slices add together, so two projectors can blend softly where they overlap (lower the overlapping slices' opacity).",
     "**Outlines** shows or hides the slice outlines; they are drawn on the Output monitor only, never on the projector or in recordings.",
     "**Mapping off** sends the plain picture out without losing your slices."),
   H("Saving, XML and the SVG script"),
   P("Slices are saved with the set. **Export XML** writes the map as a VekturOutputMap file (Vektur VJ's own format: points in pixels of the output size, "
     "origin top-left); **Import XML** reads one back — on iPad or in another set. On a computer, the included script turns SVGs into maps with the same "
     "code the app uses:"),
   C("node tools/svg2slices.js stage.svg stage.xml --width 1920 --height 1080   # --fit: each slice shows the whole picture"),
   P("The exported file explains its own layout in a header comment: a Transform element for the whole map, then one Slice element per slice with "
     "its Input and Output points."))

# ------------------------------------------------------------------------------------------------ 16
ch("Settings", "Everything on the settings page.",
   T(["Setting", "What it does"],
     ["Colour scheme", "Console (default), Temple, Cymatic, Phosphor, Rose, Midnight Ice, Pad Lime, Daylight."],
     ["Interface size", "Automatic, Compact (iPad mini), Standard, Large (13″ / stage)."],
     ["Audio input / Hear demo beat", "Where audio comes from — Off (the default when the app starts), Demo beat, Microphone, Audio file, Track, or the plug-in bridge — and whether you hear the demo beat."],
     ["Audio engine · Sample rate", "44.1 kHz, 48 kHz (default) or 96 kHz. The line below shows what the audio actually runs at — Bluetooth audio and some interfaces only offer certain rates, and everything follows what the device grants. Changing it restarts the audio (in a browser: tap **Restart audio now**; your set is kept)."],
     ["Audio engine · Latency", "**Low** (64-frame buffer, about 1.3 ms at 48 kHz: the tightest feel, for recent iPads), **Balanced** (128 frames, about 2.7 ms: the default) or **Stable** (512 frames: fewest dropouts with heavy sets and older iPads). While only analysing audio (synth and drums off) the buffer is longer to save power. In a plug-in host, the host sets both."],
     ["Battery Saving Mode", "Visuals at 30 frames per second (preview monitors 15) and longer audio buffers while only analysing. Good for long rehearsals on battery."],
     ["Don't Sleep Mode", "Keeps the screen on while Vektur VJ is open (on by default), so the iPad never dims or locks mid-show."],
     ["Background Audio", "On: the synth, drums and audio input keep running when you switch to another app. Off: the audio pauses and resumes when you come back."],
     ["Tempo sync", "Internal, follow audio, MIDI clock (and Host in the plug-in)."],
     ["MIDI", "**Enable MIDI Input**, **Enable MIDI Learn** and **Start MIDI Learn**, load the trigger template, clear mappings, and the **Parameter & MIDI CC list**."],
     ["OSC", "Receive OSC on a UDP port (iPad app)."],
     ["Output", "Resolution and external display."], ["User guide", "This guide."],
     ["About", "Version, who made Vektur VJ, support email, website and copyright."]))

# ------------------------------------------------------------------------------------------------ 17
ch("Troubleshooting", "Common questions.",
   T(["Problem", "Try"],
     ["Nothing reacts to sound", "Check Audio React → Input and the level meter; raise Input gain; for the microphone allow access in iPadOS Settings."],
     ["Tempo detected at half / double speed", "Use ÷2 or ×2 on the track strip."],
     ["Bars on the timeline are slightly off", "Nudge the downbeat with ◂ / ▸."],
     ["A shader shows black", "Open it in Code Lab and read the log; check the channels (an effect needs Input on iChannel0)."],
     ["A Shadertoy shader looks different", "Multi-buffer shaders aren't supported; sin-based noise varies per GPU; set iChannels to match."],
     ["Frame rate drops", "Lower the output resolution, remove heavy effects or simplify raymarch loops. Battery Saving Mode caps the visuals at 30 fps on purpose."],
     ["Crackles or dropouts in the sound", "Settings → Audio engine → **Latency**: Balanced or Stable gives the iPad more time; 48 kHz is lighter than 96 kHz."],
     ["The screen dims or locks during a show", "Turn on Settings → **Don't Sleep Mode**."],
     ["MIDI does nothing", "Check Settings → **Enable MIDI Input** (and, in a browser, allow MIDI). Notes on the synth's or drums' channel play them instead of clips."],
     ["Synth keys or drum pads feel late", "Bluetooth headphones and speakers add a delay of their own: use wired or USB audio when you play. Set Settings → Audio engine → **Latency** to Low (or Balanced if you hear crackles); in a plug-in host, lower the host's buffer size."],
     ["A note hangs, or there is no sound", "Tap **PANIC!** in the top bar, left of the audio chip: every synth voice, hanging MIDI note, the drum sequencer, recording and all effect tails stop at once, and the audio engine restarts with the same input."],
     ["Sound stopped after a call or a change of headphones", "Vektur VJ restarts its audio by itself when the interruption ends or the new device is ready. If it stays silent, tap **PANIC!** or choose the audio input again."],
     ["The plug-in shows no picture", "Open its window in the host; the plug-in keeps analysing audio while hidden."]))

# ------------------------------------------------------------------------------------------------ 18
ch("About", "Who made Vektur VJ, and how to get in touch.",
   P("**Vektur VJ** — live visual instrument for iPad. Vektur VJ is created by **DMT Cymatics — Dream Music Temple**."),
   L("Bug reports or questions: **dmtcymatics@humanoid.net** — please include your iPad model, iPadOS version and what you were doing when the problem happened.",
     "Website: **dreammusictemple.github.io** · Privacy policy: **dreammusictemple.github.io/privacy**",
     "© 2026 DMT Cymatics / Dream Music Temple. All rights reserved."),
   P("Built with Swift, SwiftUI, Metal, Rust (audio analysis, tempo detection, pitch tracking, GLSL → Metal translation) and C++ (realtime audio). "
     "Fonts: Chakra Petch, Orbitron, Audiowide, Exo 2, Rajdhani, Michroma, Oxanium, Tektur, Zen Dots, Russo One, Monoton, Major Mono Display, Share Tech Mono "
     "and Red Hat Mono, used under the SIL Open Font License 1.1 (licences included in the app)."),
   P("Shader formats: ISF is an open format by VIDVOX; Shadertoy-style GLSL is a common convention. Vektur VJ implements both with its own code. "
     "FFGL export targets the open-source FFGL SDK by Resolume. Drambo, Resolume, VDMX and Shadertoy are trademarks of their owners; Vektur VJ is not affiliated with them."))

# ================================================================================================ outputs
def md_inline(s): return s
def to_markdown():
    out = ["# Vektur VJ — User guide", "", "Created by DMT Cymatics — Dream Music Temple", ""]
    for i, c in enumerate(M, 1):
        out += [f"## {i}. {c['title']}", "", f"*{c['summary']}*", ""]
        for k, v in c["blocks"]:
            if k == "h": out += [f"### {v}", ""]
            elif k == "p": out += [v, ""]
            elif k == "list": out += [f"- {x}" for x in v] + [""]
            elif k == "code": out += ["```glsl" if "void" in v or "uniform" in v else "```", v, "```", ""]
            elif k == "table":
                out.append("| " + " | ".join(v[0]) + " |"); out.append("|" + "---|" * len(v[0]))
                out += ["| " + " | ".join(r) + " |" for r in v[1:]]; out.append("")
    return "\n".join(out)

def to_swift():
    def lit(s): return json.dumps(s, ensure_ascii=False)
    lines = ["// GENERATED by tools/manual.py — edit the guide there.", "", "public enum UserGuide {",
             "    public enum Block: Hashable, Sendable { case heading(String), paragraph(String), bullets([String]), code(String), table([[String]]) }",
             "    public struct Chapter: Identifiable, Hashable, Sendable { public let title: String; public let summary: String; public let blocks: [Block]; public var id: String { title } }",
             "    public static let chapters: [Chapter] = ["]
    for c in M:
        lines.append(f"        Chapter(title: {lit(c['title'])}, summary: {lit(c['summary'])}, blocks: [")
        for k, v in c["blocks"]:
            if k == "h": lines.append(f"            .heading({lit(v)}),")
            elif k == "p": lines.append(f"            .paragraph({lit(v)}),")
            elif k == "list": lines.append(f"            .bullets([{', '.join(lit(x) for x in v)}]),")
            elif k == "code": lines.append(f"            .code({lit(v)}),")
            elif k == "table": lines.append("            .table([" + ", ".join("[" + ", ".join(lit(x) for x in r) + "]" for r in v) + "]),")
        lines.append("        ]),")
    lines += ["    ]", "}", ""]
    # Swift string literals: json escapes \\ and \" which Swift also understands; \u escapes need Swift form
    src = "\n".join(lines)
    return re.sub(r"\\u([0-9a-fA-F]{4})", lambda m: "\\u{" + m.group(1) + "}", src)

def main():
    os.makedirs(os.path.join(ROOT, "docs"), exist_ok=True)
    open(os.path.join(ROOT, "docs/USER_GUIDE.md"), "w").write(to_markdown())
    open(os.path.join(ROOT, "native/Shared/Model/Manual.generated.swift"), "w").write(to_swift())
    web = os.path.join(ROOT, "web/vecta-vj.html")
    s = open(web).read()
    block = "/* MANUAL:BEGIN — tools/manual.py */const MANUAL = " + json.dumps(M, ensure_ascii=False) + ";/* MANUAL:END */"
    if "/* MANUAL:BEGIN" in s:
        s = re.sub(r"/\* MANUAL:BEGIN.*?/\* MANUAL:END \*/", lambda m: block, s, flags=re.S)
    else:
        anchor = "/* FEATURES:BEGIN"
        assert anchor in s
        s = s.replace(anchor, block + "\n" + anchor, 1)
    open(web, "w").write(s)
    words = sum(len(str(b[1]).split()) for c in M for b in c["blocks"])
    print(f"user guide: {len(M)} chapters, ~{words} words")

if __name__ == "__main__":
    main()
