// From Vektur Vortex (DMT CYMATICS), Core/include/vv/sound_designer.hpp — the GENERATE sound designer, used here by permission of its owner.
// Vektur Procedural Sound Designer: text description -> synthesis recipe -> stereo sample, entirely on the device.
//
// THIS IS NOT A NEURAL / MACHINE-LEARNING MODEL. It is an original, rule-based interpreter: words in the prompt vote for one
// of 16 sound archetypes and set character values (brightness, noise, resonance ...), and a DSP renderer built from
// oscillators, FM, noise, filters, formants, resonators, distortion, granular clouds and a small reverb turns that recipe
// into audio. It owes nothing to any third-party model, weights or dataset, so it is wholly owned and freely distributable.
// It is the generator behind the Sample section's GENERATE panel until a properly licensed AI model is added behind the same
// interface (docs/SOUND_GENERATOR_PLAN.md).
//
// Pure C++17, no allocation on any audio thread (it never runs there), deterministic for a given prompt + controls + seed.
#pragma once
#include <algorithm>
#include <cctype>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <functional>
#include <string>
#include <vector>

namespace vv { namespace sd {

constexpr double kPi = 3.14159265358979323846;

enum Kind { K_BASS, K_PAD, K_LEAD, K_IMPACT, K_LASER, K_RISER, K_TEXTURE, K_AMBIENCE, K_CREATURE, K_ROBOT, K_ENGINE, K_GLITCH,
            K_CHIP, K_BELL, K_DRUM, K_WHOOSH,
            // dedicated sound models (sound_models.hpp), added after the original 16 so existing kinds keep their numbers
            K_DROPLET, K_POUR, K_SPLASH, K_BUBBLES, K_STREAM, K_CLINK,                         // water & kitchen foley
            K_WHIP, K_BOING, K_BAT, K_HIT, K_CINEHIT,                                          // impacts
            K_PASSBY, K_SKID,                                                                  // vehicles
            K_BIRD, K_CAT, K_BIGCAT, K_WHALE, K_DOLPHIN, K_BABY, K_BREATH,                     // animals & breath
            K_VOICE, K_WHISPER, K_RADIO,                                                       // voices
            K_SABER, K_SONAR, K_MODEM, K_TELEPORT, K_SCAN, K_UI, K_TRANSFORM, K_ENERGY,        // sci-fi
            K_HOOVER, K_808, K_FALL, K_ACID, K_DRONE, K_PULSES,                                // synth
            K_NEURO, K_REESE, K_TALK, K_JUMPUP, K_GROWL, K_DNBKICK, K_DNBSNARE, K_NEUROHIT, K_SUBDNB, K_RESAMPLE,   // drum & bass
            K_COUNT, K_FIRST_MODEL = K_DROPLET };
inline const char* kindName(int k) {
    static const char* n[K_COUNT] = {"Bass", "Pad", "Synth", "Impact", "Laser", "Riser", "Texture", "Ambience", "Creature", "Robot voice",
                                     "Engine", "Glitch", "Chiptune", "Bell & metal", "Drum", "Whoosh",
                                     "Water droplets", "Pouring liquid", "Splash", "Underwater bubbles", "Stream & pool", "Glass & ceramic",
                                     "Whip crack", "Boing & bounce", "Bat & ball", "Material impact", "Cinematic hit",
                                     "Vehicle pass-by", "Tyre skid",
                                     "Birdsong", "Cat", "Big cat growl", "Whale song", "Dolphin", "Baby laughter", "Breathing",
                                     "Singing & choir", "Whisper", "Radio transmission",
                                     "Energy blade", "Sonar & radar", "Modem & data", "Teleport", "Scanner", "Interface sounds", "Mech transform", "Energy pulse",
                                     "Hoover", "808 sub drop", "Synth fall", "Acid sweep", "Dark drone", "Rhythmic pulses",
                                     "Neuro bass", "Reese bass", "Talking bass", "Jump-up bass", "FM growl", "DnB kick", "DnB snare crack", "Neuro hit & stab", "Clean DnB sub", "Resampled monster"};
    return n[std::max(0, std::min(K_COUNT - 1, k))];
}
/// UI grouping: 0 Original, 1 Water & foley, 2 Impacts, 3 Vehicles, 4 Animals, 5 Voices, 6 Sci-fi, 7 Synth.
inline int kindCategory(int k) {
    if (k < K_FIRST_MODEL) return 0; if (k <= K_CLINK) return 1; if (k <= K_CINEHIT) return 2; if (k <= K_SKID) return 3;
    if (k <= K_BREATH) return 4; if (k <= K_RADIO) return 5; if (k <= K_ENERGY) return 6; if (k <= K_PULSES) return 7; return 8;
}
inline const char* categoryName(int c) { static const char* n[9] = {"Original", "Water & foley", "Impacts", "Vehicles", "Animals", "Voices", "Sci-fi", "Synth", "Drum & bass"}; return n[std::max(0, std::min(8, c))]; }

/// User controls. Every one of them changes the render (tests check that).
struct Controls {
    double duration = 4;          // seconds, 0.25 ... 12
    double brightness = 0.5;      // 0 dark ... 1 bright
    double complexity = 0.5;      // harmonic complexity
    double noise = 0.5;           // noise content
    double transient = 0.5;       // attack strength
    double texture = 0.5;         // grain / roughness
    double density = 0.5;         // events / voices per second
    double evolution = 0.5;       // how much it changes over time
    double resonance = 0.5;
    uint32_t seed = 1;
    int sampleRate = 48000;
    // expansion controls; the defaults leave every original sound exactly as before
    double pitchSemis = 0;        // -24 ... +24
    double pitchMove = 0;         // -1 falling ... +1 rising
    double width = 0.5;           // stereo width (0.5 = the model's natural width)
    double distance = 0.3;        // 0 close ... 1 far (beyond 0.35 also muffles and adds space)
    double direction = 0;         // pass-bys: +1 left to right, -1 right to left, 0 from the words
    double speed = 0.5, doppler = 0.5, timing = 0.5;   // pass-by speed, Doppler strength, when it passes (0..1 of the length)
    double intensity = 0.5, decay = 0.5, modulation = 0.5, variation = 0.5;
    double layers = 2;            // 0 ... 8 (voices in a choir, birds in a chorus, layers in a hit ...)
    double wet = -1;              // reverb amount, -1 = from the words
    bool reverse = false;
    int forceKind = -1;           // -1 = from the description, else a Kind
    const volatile int* cancel = nullptr;   // set *cancel != 0 from another thread to stop early
};

/// What the interpreter understood.
struct Recipe {
    int kind = K_PAD; double score[K_COUNT] = {};
    double pitch = 110;            // Hz
    double distortion = 0, metallic = 0, space = 0.25, tail = 0.5, wobble = 0, darkness = 0, detune = 0.3, fm = 0;
    bool rain = false, thunder = false, wind = false, ocean = false, fire = false;
    int engineShape = 0;           // bit 1 start, 2 accelerate, 4 shut down
    bool rising = false, falling = false, stutter = false, vintage = false, vocal = false;
    std::vector<std::string> understood;   // the words that mattered, for the UI
    int second = -1; double secondMix = 0;  // a second archetype blended in when the description mixes ideas
    double seconds = 0;                     // a length written in the description ("3 seconds"), 0 = none
    double pitchMul = 1, notePitch = 0;     // register words and an explicit note name
};
inline double basePitch(int k) { static const double b[16] = {55, 220, 220, 50, 1600, 200, 110, 0, 160, 120, 45, 200, 523, 440, 60, 0}; return k >= 0 && k < 16 ? b[k] : 0; }
inline double pitchFor(const Recipe& r, int k) { return r.notePitch > 0 ? r.notePitch : basePitch(k) * r.pitchMul; }

inline std::string lower(std::string s) { for (auto& c : s) c = (char)std::tolower((unsigned char)c); return s; }
inline bool has(const std::string& s, const char* w) { return s.find(w) != std::string::npos; }

inline Recipe interpret(const std::string& prompt) {
    Recipe r; const std::string p = " " + lower(prompt) + " ";
    struct V { const char* w; int k; double v; };
    static const V votes[] = {
        {"bass", K_BASS, 3}, {"sub", K_BASS, 2.5}, {"808", K_BASS, 3}, {"reese", K_BASS, 3}, {"wobble", K_BASS, 1.5},
        {"pad", K_PAD, 3}, {"warm", K_PAD, 1}, {"lush", K_PAD, 1.5}, {"string", K_PAD, 1.5}, {"choir", K_PAD, 1.5},
        {"lead", K_LEAD, 3}, {"synth", K_LEAD, 1.2}, {"pluck", K_LEAD, 2.5}, {"arp", K_LEAD, 1.5}, {"fm ", K_LEAD, 1.5},
        {"impact", K_IMPACT, 3}, {"hit", K_IMPACT, 2}, {"boom", K_IMPACT, 3}, {"thunderous", K_IMPACT, 2.5}, {"slam", K_IMPACT, 2.5}, {"explosion", K_IMPACT, 3}, {"crash", K_IMPACT, 1.5},
        {"laser", K_LASER, 3.5}, {"zap", K_LASER, 3}, {"blaster", K_LASER, 3}, {"pew", K_LASER, 3}, {"weapon", K_LASER, 1.5}, {"phaser", K_LASER, 1.5},
        {"riser", K_RISER, 3.5}, {"rising", K_RISER, 2}, {"build", K_RISER, 1.5}, {"uplifter", K_RISER, 3}, {"tension", K_RISER, 1.5},
        {"texture", K_TEXTURE, 2.5}, {"soundscape", K_TEXTURE, 3}, {"granular", K_TEXTURE, 3}, {"atmosphere", K_TEXTURE, 2}, {"drone", K_TEXTURE, 2.5}, {"evolving", K_TEXTURE, 1},
        {"rain", K_AMBIENCE, 4}, {"storm", K_AMBIENCE, 3}, {"wind", K_AMBIENCE, 3}, {"ocean", K_AMBIENCE, 3.5}, {"waves", K_AMBIENCE, 2}, {"fire", K_AMBIENCE, 3}, {"crackl", K_AMBIENCE, 2.5}, {"forest", K_AMBIENCE, 2},
        {"creature", K_CREATURE, 3.5}, {"alien", K_CREATURE, 2}, {"monster", K_CREATURE, 3.5}, {"scream", K_CREATURE, 3}, {"growl", K_CREATURE, 3}, {"roar", K_CREATURE, 3}, {"howl", K_CREATURE, 2.5}, {"beast", K_CREATURE, 3},
        {"robot", K_ROBOT, 4}, {"vocoder", K_ROBOT, 3.5}, {"android", K_ROBOT, 3}, {"cyborg", K_ROBOT, 3}, {"voice", K_ROBOT, 1.2},
        {"engine", K_ENGINE, 4}, {"motor", K_ENGINE, 3.5}, {"turbine", K_ENGINE, 3}, {"jet", K_ENGINE, 2.5}, {"spaceship", K_ENGINE, 2}, {"accelerat", K_ENGINE, 1.5}, {"machine", K_ENGINE, 1.5},
        {"glitch", K_GLITCH, 4}, {"stutter", K_GLITCH, 2.5}, {"bitcrush", K_GLITCH, 2}, {"broken", K_GLITCH, 1.5}, {"digital", K_GLITCH, 1},
        {"chiptune", K_CHIP, 4}, {"8-bit", K_CHIP, 4}, {"8 bit", K_CHIP, 4}, {"power-up", K_CHIP, 3.5}, {"power up", K_CHIP, 3.5}, {"powerup", K_CHIP, 3.5}, {"coin", K_CHIP, 3}, {"arcade", K_CHIP, 1.5}, {"retro game", K_CHIP, 2.5},
        {"bell", K_BELL, 3.5}, {"chime", K_BELL, 3}, {"gong", K_BELL, 3}, {"metal", K_BELL, 1}, {"anvil", K_BELL, 3}, {"glass", K_BELL, 2},
        {"kick", K_DRUM, 4}, {"snare", K_DRUM, 4}, {"hi-hat", K_DRUM, 4}, {"hihat", K_DRUM, 4}, {"hat ", K_DRUM, 3}, {"clap", K_DRUM, 3.5}, {"drum", K_DRUM, 3}, {"tom ", K_DRUM, 3}, {"percussion", K_DRUM, 2.5},
        {"growling", K_BASS, 0.5}, {"rumble", K_BASS, 2}, {"low end", K_BASS, 2}, {"bassline", K_BASS, 3}, {"throb", K_BASS, 1.5},
        {"ambient", K_PAD, 2}, {"dreamy", K_PAD, 1.5}, {"ethereal", K_PAD, 2}, {"swell", K_PAD, 2}, {"organ", K_PAD, 2}, {"chord", K_PAD, 1.5}, {"strings", K_PAD, 1},
        {"melody", K_LEAD, 2}, {"stab", K_LEAD, 2}, {"saw", K_LEAD, 1}, {"square", K_LEAD, 1}, {"keys", K_LEAD, 1.5}, {"piano", K_LEAD, 1.5}, {"brass", K_LEAD, 1.5},
        {"punch", K_IMPACT, 1.5}, {"thud", K_IMPACT, 2.5}, {"smash", K_IMPACT, 2.5}, {"collision", K_IMPACT, 2.5}, {"trailer", K_IMPACT, 1.5}, {"blast", K_IMPACT, 2}, {"detonat", K_IMPACT, 3}, {"bang", K_IMPACT, 2.5}, {"stomp", K_IMPACT, 2},
        {"ray", K_LASER, 2}, {"beam", K_LASER, 2}, {"shot", K_LASER, 1.5}, {"gun", K_LASER, 1.5}, {"pulse", K_LASER, 1}, {"sci-fi weapon", K_LASER, 2},
        {"sweep", K_RISER, 2}, {"build-up", K_RISER, 2.5}, {"buildup", K_RISER, 2.5}, {"ascend", K_RISER, 2}, {"climb", K_RISER, 1.5}, {"suspense", K_RISER, 1.5},
        {"noise", K_TEXTURE, 1}, {"hum", K_TEXTURE, 1.5}, {"buzz", K_TEXTURE, 1.5}, {"crackle", K_TEXTURE, 0.5}, {"bed", K_TEXTURE, 1.5}, {"cloud", K_TEXTURE, 2}, {"haze", K_TEXTURE, 2}, {"eerie", K_TEXTURE, 1}, {"haunt", K_TEXTURE, 1.5}, {"ghost", K_TEXTURE, 1.5}, {"underwater", K_TEXTURE, 1.5}, {"organic", K_TEXTURE, 1},
        {"thunder", K_AMBIENCE, 2.5}, {"water", K_AMBIENCE, 2}, {"stream", K_AMBIENCE, 2}, {"river", K_AMBIENCE, 2.5}, {"jungle", K_AMBIENCE, 2.5}, {"city", K_AMBIENCE, 2}, {"crowd", K_AMBIENCE, 2}, {"room tone", K_AMBIENCE, 3}, {"breeze", K_AMBIENCE, 2.5}, {"campfire", K_AMBIENCE, 3}, {"weather", K_AMBIENCE, 2},
        {"snarl", K_CREATURE, 3}, {"hiss", K_CREATURE, 1.5}, {"screech", K_CREATURE, 3}, {"shriek", K_CREATURE, 3}, {"dragon", K_CREATURE, 3}, {"zombie", K_CREATURE, 3}, {"demon", K_CREATURE, 3}, {"animal", K_CREATURE, 2}, {"whale", K_CREATURE, 2.5}, {"insect", K_CREATURE, 2}, {"breath", K_CREATURE, 1.5}, {"moan", K_CREATURE, 2.5}, {"groan", K_CREATURE, 2.5},
        {"speech", K_ROBOT, 2}, {"talk", K_ROBOT, 2}, {"announcer", K_ROBOT, 2}, {"computer", K_ROBOT, 2}, {"ai voice", K_ROBOT, 3}, {"transmission", K_ROBOT, 1.5}, {"radio", K_ROBOT, 1}, {"mechanical voice", K_ROBOT, 3},
        {"car", K_ENGINE, 2.5}, {"vehicle", K_ENGINE, 2.5}, {"drone motor", K_ENGINE, 3}, {"helicopter", K_ENGINE, 3}, {"generator", K_ENGINE, 2}, {"thruster", K_ENGINE, 3}, {"hover", K_ENGINE, 2}, {"rocket", K_ENGINE, 2.5}, {"idle", K_ENGINE, 1.5}, {"rev ", K_ENGINE, 2}, {"factory", K_ENGINE, 1.5},
        {"glitchy", K_GLITCH, 0.5}, {"error", K_GLITCH, 2.5}, {"malfunction", K_GLITCH, 3}, {"corrupt", K_GLITCH, 3}, {"data", K_GLITCH, 1.5}, {"computer error", K_GLITCH, 2}, {"static", K_GLITCH, 1.5}, {"bleep", K_GLITCH, 1}, {"click", K_GLITCH, 1},
        {"game", K_CHIP, 1.5}, {"pickup", K_CHIP, 2.5}, {"jump", K_CHIP, 2.5}, {"level up", K_CHIP, 3}, {"1up", K_CHIP, 3}, {"nes", K_CHIP, 2.5}, {"gameboy", K_CHIP, 3}, {"c64", K_CHIP, 3}, {"bleep", K_CHIP, 1.5}, {"blip", K_CHIP, 2},
        {"ding", K_BELL, 3}, {"ring", K_BELL, 1.5}, {"tinkle", K_BELL, 2.5}, {"sparkle", K_BELL, 2}, {"magic", K_BELL, 1.5}, {"crystal", K_BELL, 2.5}, {"church bell", K_BELL, 3}, {"music box", K_BELL, 2.5}, {"glockenspiel", K_BELL, 3}, {"bowl", K_BELL, 2},
        {"beat", K_DRUM, 1.5}, {"knock", K_DRUM, 2.5}, {"tap", K_DRUM, 1.5}, {"rimshot", K_DRUM, 3}, {"cymbal", K_DRUM, 2.5}, {"shaker", K_DRUM, 3}, {"taiko", K_DRUM, 3}, {"bongo", K_DRUM, 3}, {"conga", K_DRUM, 3}, {"heartbeat", K_DRUM, 2.5},
        {"transition", K_WHOOSH, 2.5}, {"swipe", K_WHOOSH, 2.5}, {"fly past", K_WHOOSH, 3}, {"passing", K_WHOOSH, 1.5}, {"air", K_WHOOSH, 1}, {"zoom", K_WHOOSH, 2},
        // dedicated models: specific words outvote the broad original archetypes
        {"droplet", K_DROPLET, 5}, {"drip", K_DROPLET, 4.5}, {"water drop", K_DROPLET, 5}, {"drop of water", K_DROPLET, 5},
        {"pour", K_POUR, 5}, {"filling", K_POUR, 3}, {"liquid", K_POUR, 2.5}, {"splatter", K_POUR, 2.5},
        {"splash", K_SPLASH, 5}, {"cannonball", K_SPLASH, 4}, {"dive into", K_SPLASH, 3},
        {"bubble", K_BUBBLES, 4.5}, {"gurgl", K_BUBBLES, 4}, {"brook", K_STREAM, 4.5}, {"creek", K_STREAM, 4.5}, {"stream", K_STREAM, 2.5}, {"pool", K_STREAM, 3}, {"slosh", K_STREAM, 4}, {"lapping", K_STREAM, 4},
        {"clink", K_CLINK, 5}, {"ceramic", K_CLINK, 4}, {"kitchen", K_CLINK, 3.5}, {"cutlery", K_CLINK, 4}, {"dish", K_CLINK, 3}, {"plate", K_CLINK, 2.5}, {"mug", K_CLINK, 2.5}, {"glass", K_CLINK, 2.2},
        {"whip", K_WHIP, 5}, {"boing", K_BOING, 6}, {"sproing", K_BOING, 6}, {"bounc", K_BOING, 4.5}, {"spring", K_BOING, 4},
        {"baseball", K_BAT, 5}, {"bat ", K_BAT, 3.5}, {"home run", K_BAT, 5}, {"cricket bat", K_BAT, 5},
        {"wooden", K_HIT, 2.5}, {"rubber", K_HIT, 3}, {"heavy object", K_HIT, 5}, {"falls on", K_HIT, 3}, {"metal impact", K_HIT, 5}, {"metallic impact", K_HIT, 4}, {"wooden impact", K_HIT, 5}, {"rubber impact", K_HIT, 5}, {"object drop", K_HIT, 5}, {"knock on", K_HIT, 3},
        {"cinematic impact", K_CINEHIT, 6}, {"cinematic hit", K_CINEHIT, 6}, {"trailer hit", K_CINEHIT, 6}, {"distant boom", K_CINEHIT, 6}, {"boom", K_CINEHIT, 3.5}, {"explosive", K_CINEHIT, 4}, {"braam", K_CINEHIT, 6},
        {"pass by", K_PASSBY, 5}, {"passes", K_PASSBY, 4}, {"flyby", K_PASSBY, 5}, {"fly-by", K_PASSBY, 5}, {"fly by", K_PASSBY, 5}, {"zooming past", K_PASSBY, 5}, {"zooms past", K_PASSBY, 5}, {"drives past", K_PASSBY, 5}, {"passing", K_PASSBY, 3},
        {"motorbike", K_PASSBY, 4}, {"motorcycle", K_PASSBY, 4}, {"fighter", K_PASSBY, 3.5}, {"race car", K_PASSBY, 4}, {"racing car", K_PASSBY, 4}, {"doppler", K_PASSBY, 4}, {"left to right", K_PASSBY, 4}, {"right to left", K_PASSBY, 4},
        {"skid", K_SKID, 6}, {"tyre", K_SKID, 4}, {"tire", K_SKID, 4}, {"handbrake", K_SKID, 4},
        {"bird", K_BIRD, 5}, {"birdsong", K_BIRD, 6}, {"chirp", K_BIRD, 4}, {"tweet", K_BIRD, 4}, {"dawn chorus", K_BIRD, 6}, {"robin", K_BIRD, 5}, {"sparrow", K_BIRD, 5}, {"nightingale", K_BIRD, 5},
        {"cat ", K_CAT, 5}, {"cats", K_CAT, 5}, {"meow", K_CAT, 6}, {"miaow", K_CAT, 6}, {"purr", K_CAT, 6}, {"kitten", K_CAT, 5},
        {"tiger", K_BIGCAT, 6}, {"lion", K_BIGCAT, 6}, {"panther", K_BIGCAT, 6}, {"leopard", K_BIGCAT, 6}, {"whale", K_WHALE, 6}, {"dolphin", K_DOLPHIN, 6}, {"porpoise", K_DOLPHIN, 6},
        {"baby", K_BABY, 5}, {"giggl", K_BABY, 5}, {"laugh", K_BABY, 4.5}, {"toddler", K_BABY, 5},
        {"breathing", K_BREATH, 5}, {"breath", K_BREATH, 3}, {"panting", K_BREATH, 5}, {"inhale", K_BREATH, 4}, {"exhale", K_BREATH, 4},
        {"singing", K_VOICE, 5}, {"sing ", K_VOICE, 3.5}, {"singer", K_VOICE, 5}, {"soprano", K_VOICE, 5}, {"choir", K_VOICE, 5}, {"chorale", K_VOICE, 5}, {"vocal", K_VOICE, 3}, {"angelic", K_VOICE, 4}, {"hymn", K_VOICE, 4}, {"chant", K_VOICE, 4},
        {"whisper", K_WHISPER, 6}, {"radio", K_RADIO, 3.5}, {"astronaut", K_RADIO, 5}, {"mission control", K_RADIO, 5}, {"walkie", K_RADIO, 5}, {"distant voices", K_RADIO, 5}, {"chatter", K_RADIO, 4}, {"intercom", K_RADIO, 5},
        {"light sabre", K_SABER, 7}, {"lightsaber", K_SABER, 7}, {"light saber", K_SABER, 7}, {"laser sword", K_SABER, 7}, {"energy sword", K_SABER, 7}, {"energy blade", K_SABER, 7}, {"plasma sword", K_SABER, 7}, {"beam sword", K_SABER, 7},
        {"sonar", K_SONAR, 6}, {"radar", K_SONAR, 5}, {"ping", K_SONAR, 3}, {"submarine", K_SONAR, 4},
        {"modem", K_MODEM, 7}, {"dial-up", K_MODEM, 7}, {"dial up", K_MODEM, 6}, {"handshake", K_MODEM, 4}, {"data transmission", K_MODEM, 6}, {"fax", K_MODEM, 5},
        {"teleport", K_TELEPORT, 7}, {"beam me", K_TELEPORT, 6}, {"materializ", K_TELEPORT, 6}, {"materialis", K_TELEPORT, 6},
        {"scan", K_SCAN, 5}, {"scanner", K_SCAN, 6}, {"scanning", K_SCAN, 6},
        {"interface", K_UI, 4}, {"ui sound", K_UI, 6}, {"button", K_UI, 4}, {"notification", K_UI, 5}, {"menu", K_UI, 3}, {"hud", K_UI, 5}, {"beep", K_UI, 3},
        {"transform", K_TRANSFORM, 6}, {"servo", K_TRANSFORM, 5}, {"energy pulse", K_ENERGY, 6}, {"charging", K_ENERGY, 4}, {"charge up", K_ENERGY, 5}, {"force field", K_ENERGY, 5}, {"power core", K_ENERGY, 5},
        {"hoover", K_HOOVER, 7}, {"rave", K_HOOVER, 4}, {"808", K_808, 6}, {"sub drop", K_808, 6}, {"bass drop", K_808, 5}, {"kick drop", K_808, 5},
        {"downlifter", K_FALL, 6}, {"synth fall", K_FALL, 6}, {"descend", K_FALL, 4}, {"acid", K_ACID, 6}, {"303", K_ACID, 6}, {"squelch", K_ACID, 5},
        {"dark drone", K_DRONE, 6}, {"cinematic drone", K_DRONE, 6}, {"drone", K_DRONE, 2.4}, {"pulses", K_PULSES, 5}, {"rhythmic synth", K_PULSES, 6}, {"pulsing", K_PULSES, 4}, {"gated", K_PULSES, 4},
        // drum & bass / neurofunk / jump up
        {"neuro", K_NEURO, 7}, {"neurofunk", K_NEURO, 8}, {"neuro bass", K_NEURO, 8}, {"dnb bass", K_NEURO, 6}, {"drum and bass bass", K_NEURO, 6}, {"filthy", K_NEURO, 3}, {"edgy", K_NEURO, 2}, {"gnarly", K_NEURO, 3},
        {"reese", K_REESE, 7}, {"detuned bass", K_REESE, 6}, {"talking", K_TALK, 6}, {"talking bass", K_TALK, 8}, {"yoi", K_TALK, 7}, {"yoy", K_TALK, 7}, {"vowel bass", K_TALK, 7}, {"wow bass", K_TALK, 6},
        {"jump up", K_JUMPUP, 8}, {"jump-up", K_JUMPUP, 8}, {"jumpup", K_JUMPUP, 8}, {"wobble", K_JUMPUP, 3}, {"bouncy bass", K_JUMPUP, 5},
        {"fm growl", K_GROWL, 8}, {"growl bass", K_GROWL, 8}, {"metallic bass", K_GROWL, 6}, {"fm bass", K_GROWL, 6},
        {"dnb kick", K_DNBKICK, 8}, {"drum and bass kick", K_DNBKICK, 8}, {"punchy kick", K_DNBKICK, 4}, {"tight kick", K_DNBKICK, 4},
        {"dnb snare", K_DNBSNARE, 8}, {"snare crack", K_DNBSNARE, 7}, {"crack snare", K_DNBSNARE, 7}, {"tight snare", K_DNBSNARE, 4},
        {"neuro hit", K_NEUROHIT, 8}, {"stab", K_NEUROHIT, 3}, {"bass stab", K_NEUROHIT, 6}, {"metallic hit", K_NEUROHIT, 5}, {"dnb hit", K_NEUROHIT, 7},
        {"dnb sub", K_SUBDNB, 8}, {"clean sub", K_SUBDNB, 7}, {"sub bass", K_SUBDNB, 4},
        {"resample", K_RESAMPLE, 8}, {"monster bass", K_RESAMPLE, 7}, {"brutal", K_RESAMPLE, 4}, {"heavy bass", K_RESAMPLE, 4},
        {"whoosh", K_WHOOSH, 4}, {"swoosh", K_WHOOSH, 4}, {"swish", K_WHOOSH, 3}, {"fly-by", K_WHOOSH, 3}, {"flyby", K_WHOOSH, 3}, {"pass by", K_WHOOSH, 2.5},
    };
    for (const V& v : votes) if (has(p, v.w)) { r.score[v.k] += v.v; r.understood.push_back(v.w); }
    // character words
    struct C { const char* w; double* f; double v; };
    const C chars[] = {
        {"distort", &r.distortion, 0.6}, {"aggressive", &r.distortion, 0.5}, {"dirty", &r.distortion, 0.4}, {"gritty", &r.distortion, 0.4}, {"saturat", &r.distortion, 0.35}, {"overdriv", &r.distortion, 0.5}, {"crunch", &r.distortion, 0.4}, {"hard", &r.distortion, 0.2},
        {"metallic", &r.metallic, 0.7}, {"metal", &r.metallic, 0.5}, {"resonan", &r.metallic, 0.3}, {"clang", &r.metallic, 0.6}, {"steel", &r.metallic, 0.5},
        {"cinematic", &r.space, 0.35}, {"space station", &r.space, 0.5}, {"cave", &r.space, 0.6}, {"hall", &r.space, 0.5}, {"cathedral", &r.space, 0.7}, {"reverb", &r.space, 0.4}, {"vast", &r.space, 0.4}, {"distant", &r.space, 0.4}, {"huge", &r.space, 0.3}, {"dry", &r.space, -0.25},
        {"tail", &r.tail, 0.4}, {"long", &r.tail, 0.3}, {"short", &r.tail, -0.35}, {"tight", &r.tail, -0.3}, {"punchy", &r.tail, -0.2},
        {"psychedelic", &r.wobble, 0.6}, {"wobbl", &r.wobble, 0.6}, {"modulat", &r.wobble, 0.35}, {"vibrato", &r.wobble, 0.4}, {"warble", &r.wobble, 0.5},
        {"dark", &r.darkness, 0.45}, {"deep", &r.darkness, 0.3}, {"ominous", &r.darkness, 0.4}, {"sinister", &r.darkness, 0.4}, {"bright", &r.darkness, -0.4}, {"shimmer", &r.darkness, -0.35}, {"crisp", &r.darkness, -0.3},
        {"analog", &r.detune, 0.3}, {"warm", &r.detune, 0.25}, {"supersaw", &r.detune, 0.6}, {"wide", &r.detune, 0.3},
        {"underwater", &r.darkness, 0.5}, {"muffled", &r.darkness, 0.5}, {"lo-fi", &r.darkness, 0.3}, {"airy", &r.darkness, -0.3}, {"sparkl", &r.darkness, -0.3}, {"icy", &r.darkness, -0.25}, {"scary", &r.darkness, 0.35}, {"horror", &r.darkness, 0.45},
        {"underwater", &r.wobble, 0.4}, {"drunk", &r.wobble, 0.5}, {"seasick", &r.wobble, 0.6}, {"trippy", &r.wobble, 0.5}, {"alien", &r.wobble, 0.2},
        {"station", &r.space, 0.3}, {"tunnel", &r.space, 0.5}, {"room", &r.space, 0.2}, {"stadium", &r.space, 0.6}, {"canyon", &r.space, 0.7}, {"mountain", &r.space, 0.5}, {"church", &r.space, 0.6}, {"spacious", &r.space, 0.5}, {"echo", &r.space, 0.4}, {"close", &r.space, -0.2}, {"intimate", &r.space, -0.2},
        {"harsh", &r.distortion, 0.4}, {"brutal", &r.distortion, 0.6}, {"fuzz", &r.distortion, 0.6}, {"angry", &r.distortion, 0.4}, {"violent", &r.distortion, 0.5}, {"clean", &r.distortion, -0.3}, {"soft", &r.distortion, -0.2}, {"gentle", &r.distortion, -0.25},
        {"lingering", &r.tail, 0.4}, {"sustained", &r.tail, 0.4}, {"decay", &r.tail, 0.2}, {"brief", &r.tail, -0.35}, {"snappy", &r.tail, -0.3}, {"quick", &r.tail, -0.25}, {"staccato", &r.tail, -0.4},
        {"robotic", &r.metallic, 0.3}, {"industrial", &r.metallic, 0.4}, {"tinny", &r.metallic, 0.4}, {"hollow", &r.metallic, 0.3},
        {"fm", &r.fm, 0.6}, {"bell", &r.fm, 0.3}, {"complex", &r.fm, 0.3}, {"harmonic", &r.fm, 0.15},
    };
    for (const C& c : chars) if (has(p, c.w)) { *c.f += c.v; r.understood.push_back(c.w); }
    r.rain = has(p, "rain"); r.thunder = has(p, "thunder"); r.wind = has(p, "wind") || has(p, "storm"); r.ocean = has(p, "ocean") || has(p, "waves") || has(p, "surf"); r.fire = has(p, "fire") || has(p, "crackl");
    if (has(p, "start")) r.engineShape |= 1; if (has(p, "accelerat") || has(p, "rev")) r.engineShape |= 2; if (has(p, "shut") || has(p, "stop") || has(p, "power down") || has(p, "spinning down")) r.engineShape |= 4;
    r.rising = has(p, "rising") || has(p, "riser") || has(p, "up ") || has(p, "power-up") || has(p, "power up"); r.falling = has(p, "falling") || has(p, "drop") || has(p, "down ");
    r.stutter = has(p, "stutter") || has(p, "rhythmic") || has(p, "chop"); r.vintage = has(p, "vintage") || has(p, "1980") || has(p, "80s") || has(p, "retro");
    r.vocal = has(p, "voice") || has(p, "vocal") || has(p, "scream") || has(p, "speech");
    // archetype: highest vote; nothing recognised -> a texture
    int best = K_TEXTURE; double bs = 0; for (int k = 0; k < K_COUNT; k++) if (r.score[k] > bs) { bs = r.score[k]; best = k; }
    r.kind = best;
    int sec = -1; double ss = 0; for (int k = 0; k < K_COUNT; k++) if (k != best && r.score[k] > ss) { ss = r.score[k]; sec = k; }
    const bool alike = (best == K_RISER && sec == K_WHOOSH) || (best == K_WHOOSH && sec == K_RISER) || (best == K_PAD && sec == K_LEAD) || (best == K_LEAD && sec == K_PAD);
    // a dedicated model is blended only with another model or an ambience bed: its words ("motorbike", "sub drop") also
    // feed the broad originals (engine, bass), and layering those would smear the model's own movement and pitch
    const bool modelClash = best >= K_FIRST_MODEL && sec >= 0 && sec < K_FIRST_MODEL && sec != K_AMBIENCE;
    if (sec >= 0 && bs > 0 && ss >= 0.4 * bs && !alike && !modelClash) { r.second = sec; r.secondMix = std::min(0.85, 0.3 + 0.55 * ss / bs); }
    // a length written in the text: "3 seconds", "1.5 s", "2 sec", "half a second"
    if (has(p, "half a second")) r.seconds = 0.5;
    for (size_t i = 0; i + 1 < p.size(); i++) {
        if (!std::isdigit((unsigned char)p[i]) || (i > 0 && (std::isalnum((unsigned char)p[i - 1]) || p[i - 1] == '.'))) continue;
        size_t j = i; double v = 0; while (j < p.size() && std::isdigit((unsigned char)p[j])) v = v * 10 + (p[j++] - '0');
        if (j < p.size() && p[j] == '.') { double f = 0.1; j++; while (j < p.size() && std::isdigit((unsigned char)p[j])) { v += (p[j++] - '0') * f; f *= 0.1; } }
        size_t q = j; while (q < p.size() && p[q] == ' ') q++;
        const std::string rest = p.substr(q, 8);
        const bool secWord = rest.rfind("sec", 0) == 0, sOnly = rest.rfind("s ", 0) == 0 || rest.rfind("s,", 0) == 0 || rest.rfind("s.", 0) == 0;
        // "80s" / "1980s" are decades, not lengths
        if (v > 0 && v <= 60 && (secWord || (sOnly && (q > j || v < 10)))) { r.seconds = std::max(0.25, std::min(12.0, v)); r.understood.push_back(p.substr(i, q - i) + "s"); break; }
    }
    // pitch: register words and note names (e.g. "C2", "A3")
    r.pitch = basePitch(r.kind);   // 0 for the dedicated models: they set their own pitch from the words and controls
    if (has(p, "sub")) r.pitch *= 0.5; if (has(p, "deep") || has(p, "low")) r.pitch *= 0.7; if (has(p, "high") || has(p, "tiny") || has(p, "small")) r.pitch *= 1.8; if (has(p, "huge") || has(p, "giant")) r.pitch *= 0.6;
    static const char* notes = "c d ef g a b"; // index = semitone for natural notes
    for (size_t i = 1; i + 1 < p.size(); i++) {
        const char c = p[i]; const char* q = std::strchr(notes, c); if (!q || c == ' ' || p[i - 1] != ' ') continue;
        size_t j = i + 1; int semi = (int)(q - notes); if (p[j] == '#') { semi++; j++; } else if (p[j] == 'b' && std::isdigit((unsigned char)p[j + 1])) { semi--; j++; }
        if (!std::isdigit((unsigned char)p[j]) || (j + 1 < p.size() && std::isalnum((unsigned char)p[j + 1]))) continue;
        const int oct = p[j] - '0'; r.notePitch = 440.0 * std::pow(2.0, ((oct + 1) * 12 + semi - 69) / 12.0); r.understood.push_back(p.substr(i, j - i + 1)); break;
    }
    if (basePitch(r.kind) > 0) r.pitchMul = r.pitch / basePitch(r.kind);
    r.pitch = pitchFor(r, r.kind);
    r.space = std::max(0.0, std::min(1.0, r.space)); r.tail = std::max(0.05, std::min(1.0, r.tail)); r.distortion = std::min(1.0, r.distortion);
    r.metallic = std::min(1.0, r.metallic); r.wobble = std::min(1.0, r.wobble); r.darkness = std::max(-1.0, std::min(1.0, r.darkness)); r.fm = std::min(1.0, r.fm);
    return r;
}

// ---------------------------------------------------------------- DSP helpers
struct Rng { uint32_t s; explicit Rng(uint32_t v) : s(v ? v : 0x9e3779b9u) {} double u() { s ^= s << 13; s ^= s >> 17; s ^= s << 5; return (s & 0xffffff) / 16777216.0; } double b() { return u() * 2 - 1; } };
struct Svf {   // state-variable filter (Chamberlin/Simper style), 0 lp 1 bp 2 hp
    double ic1 = 0, ic2 = 0;
    double run(double x, double fc, double q, double sr, int mode) {
        const double g = std::tan(kPi * std::min(fc, sr * 0.45) / sr), k = 1.0 / std::max(0.5, q), a1 = 1 / (1 + g * (g + k)), a2 = g * a1, a3 = g * a2;
        const double v3 = x - ic2, v1 = a1 * ic1 + a2 * v3, v2 = ic2 + a2 * ic1 + a3 * v3; ic1 = 2 * v1 - ic1; ic2 = 2 * v2 - ic2;
        return mode == 0 ? v2 : mode == 1 ? v1 : x - k * v1 - v2;
    }
};
struct Pink { double b0 = 0, b1 = 0, b2 = 0; double run(double w) { b0 = 0.99765 * b0 + w * 0.099046; b1 = 0.963 * b1 + w * 0.2965164; b2 = 0.57 * b2 + w * 1.0526913; return (b0 + b1 + b2 + w * 0.1848) * 0.2; } };
struct Brown { double y = 0; double run(double w) { y = (y + 0.02 * w) / 1.02; return y * 3.5; } };
inline double saw(double ph) { return 2 * (ph - std::floor(ph)) - 1; }
inline double sq(double ph, double d = 0.5) { return (ph - std::floor(ph)) < d ? 1 : -1; }
inline double tri(double ph) { const double x = ph - std::floor(ph); return x < 0.5 ? 4 * x - 1 : 3 - 4 * x; }
inline double sn(double ph) { return std::sin(2 * kPi * ph); }
inline double shape(double x, double drive) { return drive <= 0 ? x : std::tanh(x * (1 + drive * 8)) / std::tanh(1 + drive * 8); }

/// Small stereo reverb (Schroeder-Moorer: 4 damped combs + 2 allpasses per side), mixed by `wet`.
inline void reverb(std::vector<float>& L, std::vector<float>& R, int sr, double size, double wet, double damp) {
    if (wet <= 0.001) return;
    const double sc = sr / 44100.0 * (0.6 + 0.8 * size);
    const int cl[4] = {1116, 1188, 1277, 1356}, al[2] = {556, 441};
    for (int side = 0; side < 2; side++) {
        std::vector<float>& X = side ? R : L; const int spread = side ? 23 : 0; std::vector<std::vector<float>> cb(4), ab(2); int ci[4] = {}, ai[2] = {}; double lp[4] = {};
        for (int k = 0; k < 4; k++) cb[k].assign((size_t)std::max(8.0, (cl[k] + spread) * sc), 0.f);
        for (int k = 0; k < 2; k++) ab[k].assign((size_t)std::max(8.0, (al[k] + spread) * sc), 0.f);
        const double fb = 0.70 + 0.27 * size;
        for (size_t n = 0; n < X.size(); n++) {
            const double in = X[n] * 0.25; double o = 0;
            for (int k = 0; k < 4; k++) { float& c = cb[k][ci[k]]; const double y = c; lp[k] = y * (1 - damp) + lp[k] * damp; c = (float)(in + lp[k] * fb); o += y; ci[k] = (ci[k] + 1) % (int)cb[k].size(); }
            for (int k = 0; k < 2; k++) { float& a = ab[k][ai[k]]; const double y = a; a = (float)(o + y * 0.5); o = y - o * 0.5; ai[k] = (ai[k] + 1) % (int)ab[k].size(); }
            X[n] = (float)(X[n] * (1 - wet * 0.5) + o * wet);
        }
    }
}

// ---------------------------------------------------------------- renderer
struct Result { int sampleRate = 48000; std::vector<float> L, R; Recipe recipe; };

}} // namespace vv::sd
#include "sound_models.hpp"
#include "dnb_models.hpp"
namespace vv { namespace sd {

inline void renderModel(const std::string& prompt, const Controls& c, int kind, Rng& rng, Result& out) {
    const std::string p = " " + lower(prompt) + " ";
    models::Buf b{out.L, out.R, c.sampleRate, (int)out.L.size()};
    models::Ctx x{p, c, rng, b, c.duration, rng.b() * c.variation};
    using namespace models;
    switch (kind) {
    case K_DROPLET: droplet(x); break; case K_POUR: pour(x); break; case K_SPLASH: splash(x); break; case K_BUBBLES: bubbles(x); break;
    case K_STREAM: stream(x); break; case K_CLINK: clink(x); break;
    case K_WHIP: whip(x); break; case K_BOING: boing(x); break; case K_BAT: bat(x); break; case K_HIT: materialHit(x); break; case K_CINEHIT: cineHit(x); break;
    case K_PASSBY: passby(x); break; case K_SKID: skid(x); break;
    case K_BIRD: bird(x); break; case K_CAT: cat(x); break; case K_BIGCAT: bigCat(x); break; case K_WHALE: whale(x); break; case K_DOLPHIN: dolphin(x); break;
    case K_BABY: babyLaugh(x); break; case K_BREATH: breath(x); break;
    case K_VOICE: voice(x); break; case K_WHISPER: whisper(x); break; case K_RADIO: radio(x); break;
    case K_SABER: saber(x); break; case K_SONAR: sonar(x); break; case K_MODEM: modem(x); break; case K_TELEPORT: teleport(x); break;
    case K_SCAN: scanner(x); break; case K_UI: uiBlips(x); break; case K_TRANSFORM: transform(x); break; case K_ENERGY: energy(x); break;
    case K_HOOVER: hoover(x); break; case K_808: sub808(x); break; case K_FALL: fall(x); break; case K_ACID: acid(x); break;
    case K_DRONE: drone(x); break; case K_PULSES: pulses(x); break;
    case K_NEURO: dnb::neuro(x); break; case K_REESE: dnb::reese(x); break; case K_TALK: dnb::talking(x); break; case K_JUMPUP: dnb::jumpUp(x); break;
    case K_GROWL: dnb::growl(x); break; case K_DNBKICK: dnb::kick(x); break; case K_DNBSNARE: dnb::snare(x); break; case K_NEUROHIT: dnb::hit(x); break;
    case K_SUBDNB: dnb::sub(x); break; case K_RESAMPLE: dnb::resampled(x); break;
    default: break;
    }
}

inline Result renderLayer(const std::string& prompt, const Controls& c, const Recipe& rIn, int kind, uint32_t salt) {
    Result out; out.recipe = rIn; out.sampleRate = c.sampleRate; Recipe r = rIn; r.kind = kind; r.pitch = pitchFor(rIn, kind);
    const int sr = c.sampleRate, N = (int)(c.duration * sr); const double dt = 1.0 / sr, T = c.duration;
    out.L.assign((size_t)N, 0.f); out.R.assign((size_t)N, 0.f);
    uint32_t ph32 = 2166136261u; for (unsigned char ch : lower(prompt)) { ph32 ^= ch; ph32 *= 16777619u; }   // FNV-1a: the same on every platform
    Rng rng(c.seed * 2654435761u + ph32 + salt * 0x9e3779b9u);
    if (kind >= K_FIRST_MODEL) { renderModel(prompt, c, kind, rng, out); return out; }
    // character: controls and prompt words combine
    const double bright = std::max(0.0, std::min(1.0, c.brightness - 0.35 * r.darkness));
    const double noiseAmt = c.noise, trans = c.transient, cplx = std::max(c.complexity, r.fm), tex = c.texture, dens = c.density, evo = c.evolution;
    const double reso = std::min(0.98, c.resonance * 0.8 + r.metallic * 0.3), drive = std::min(1.0, r.distortion + tex * 0.15);
    const double cutBase = 200 * std::pow(60.0, bright);   // 200 Hz ... 12 kHz
    const double var = rng.b() * 0.08;                     // per-seed variation of pitch / timbre
    const double pitch = r.pitch * (1 + var * 0.5);
    const double tailT = 0.15 + r.tail * T * 0.9;          // decay time
    Svf f1, f2, f3, f4; Pink pk; Brown br; double ph[8] = {}, phm = 0, lfo = rng.u();
    for (int k = 0; k < 8; k++) ph[k] = rng.u();
    const double det[7] = {0, -1, 1, -2, 2, -3, 3};
    // percussive events for textures / glitch / ambience
    std::vector<double> evT; std::vector<double> evA; std::vector<double> evP;
    auto envAD = [&](double t, double a, double d) { if (t < a) return t / std::max(1e-4, a); return std::exp(-(t - a) / std::max(1e-3, d)); };
    // glitch: a stutter grid
    const double gridHz = 4 + 12 * dens; double holdV = 0; int lastCell = -1; double cellGate = 1;
    for (int n = 0; n < N; n++) {
        const double t = n * dt, k = t / T;                // k: 0..1 through the sample
        lfo += (0.2 + 6 * r.wobble + 2 * evo * 0.3) * dt;
        const double wob = std::sin(2 * kPi * lfo) * (r.wobble * 0.5 + evo * 0.15);
        const double w = rng.b();
        double x = 0, y = 0;   // left / right before effects
        switch (r.kind) {
        case K_BASS: {
            const double f = pitch * (1 + 0.012 * wob) * (r.falling ? std::pow(0.5, k) : 1);
            double s = 0; const int voices = 1 + (int)(r.detune * 4);
            for (int v = 0; v < voices; v++) { ph[v] += f * (1 + det[v] * 0.004 * (0.5 + r.detune)) * dt; s += saw(ph[v]) * (1 - 0.5 * cplx) + sq(ph[v] * 0.5) * 0.5 * cplx; }
            ph[7] += f * 0.5 * dt; s = s / voices + sn(ph[7]) * (0.8 - 0.4 * bright);
            const double fc = cutBase * (0.35 + 0.65 * (0.5 + 0.5 * wob)) * (1 + 2 * trans * std::exp(-t * 18));
            s = f1.run(s, fc, 0.7 + reso * 6, sr, 0);
            if (r.metallic > 0) s += f2.run(s, f * 7.1, 12 * r.metallic + 2, sr, 1) * r.metallic * 0.6;
            x = y = shape(s, drive) * envAD(t, 0.004, tailT * 1.5) + noiseAmt * 0.05 * w;
            break; }
        case K_PAD: case K_LEAD: {
            const bool lead = r.kind == K_LEAD; const double f = pitch * (1 + 0.006 * wob);
            const int voices = lead ? 3 : 7; double sl = 0, srr = 0;
            for (int v = 0; v < voices; v++) {
                const double dv = det[v] * (0.002 + 0.006 * r.detune); ph[v] += f * (1 + dv) * dt;
                double o = saw(ph[v]) * (1 - cplx * 0.6) + sq(ph[v], 0.3 + 0.2 * std::sin(t * 0.7 + v)) * cplx * 0.4;
                if (r.fm > 0) { phm += f * 3.5 * dt / voices; o = sn(ph[v] + r.fm * 1.5 * sn(phm) * (1 - 0.5 * k)); }
                (v % 2 ? srr : sl) += o; if (v == 0) { sl += o * 0.5; srr += o * 0.5; }
            }
            const double sweep = lead ? (0.4 + 0.6 * std::exp(-t * (3 + 6 * trans))) : (0.3 + 0.7 * (0.5 + 0.5 * std::sin(2 * kPi * k * (0.5 + evo) + lfo * 0.3)) * (0.4 + 0.6 * evo));
            const double fc = cutBase * sweep;
            sl = f1.run(sl / voices * 2, fc, 0.8 + reso * 5, sr, 0); srr = f2.run(srr / voices * 2, fc * 1.03, 0.8 + reso * 5, sr, 0);
            const double e = lead ? envAD(t, 0.003 + 0.02 * (1 - trans), tailT) : std::min(1.0, t / (0.3 + 1.2 * (1 - trans))) * std::min(1.0, (T - t) / (0.25 * T + 0.05));
            const double air = pk.run(w) * noiseAmt * 0.15;
            x = shape(sl, drive * 0.6) * e + air * e; y = shape(srr, drive * 0.6) * e + air * e;
            break; }
        case K_IMPACT: {
            const double boom = sn(ph[0] += (pitch * (0.5 + 2.5 * std::exp(-t * 14))) * dt) * envAD(t, 0.001, 0.2 + tailT * 0.5);
            const double crack = f1.run(w, cutBase * 1.5, 0.7, sr, 0) * envAD(t, 0.0005, 0.03 + 0.08 * tex) * (0.5 + trans);
            const double rumble = f2.run(br.run(w), 120 + 200 * bright, 0.7, sr, 0) * envAD(t, 0.01, tailT) * (0.4 + noiseAmt);
            double metal = 0; if (r.metallic > 0 || reso > 0.5) { metal = f3.run(w * envAD(t, 0.0005, 0.05), 340 + 900 * bright, 30 + 60 * reso, sr, 1) * 3 + f4.run(w * envAD(t, 0.0005, 0.05), 870 + 1500 * bright, 30 + 60 * reso, sr, 1) * 3; metal *= std::exp(-t / (0.3 + tailT)) * (r.metallic + 0.3 * reso); }
            x = y = shape(boom * 0.9 + crack + rumble + metal, drive);
            break; }
        case K_LASER: {
            const double f = pitch * std::pow(r.rising ? 2.0 : 0.12, std::pow(k, 0.6 + 0.6 * (1 - trans))) * (1 + 0.02 * wob);
            ph[0] += f * dt; ph[1] += f * 1.5 * dt;
            double s = sq(ph[0], 0.25 + 0.2 * cplx) * 0.7 + saw(ph[1]) * 0.3 * cplx;
            if (r.vintage) s = std::round(s * 6) / 6;
            s = f1.run(s, cutBase * 1.5, 1 + reso * 6, sr, 0);
            x = y = shape(s, drive) * envAD(t, 0.001, tailT * 0.5 + 0.05) + noiseAmt * 0.08 * w * std::exp(-t * 20);
            break; }
        case K_RISER: case K_WHOOSH: {
            const bool wh = r.kind == K_WHOOSH; const double env2 = wh ? std::pow(std::sin(kPi * k), 2.0) : std::pow(k, 1.5);
            const double fc = wh ? 300 + 5000 * bright * std::sin(kPi * k) : 200 + cutBase * 1.4 * std::pow(k, 1.3);
            const double ns = f1.run(w, fc, 1 + reso * 8, sr, 1) * (0.5 + noiseAmt);
            double tone = 0; if (!wh) { ph[0] += pitch * std::pow(4.0, k) * dt; ph[1] += pitch * std::pow(4.0, k) * 1.01 * dt; tone = (saw(ph[0]) + saw(ph[1])) * 0.25 * (1 - noiseAmt * 0.6); tone = f2.run(tone, fc, 1, sr, 0); }
            const double pan = wh ? (k * 2 - 1) * 0.9 : 0.3 * std::sin(t * 3);
            const double s = shape(ns + tone, drive) * env2;
            x = s * (1 - pan) * 0.7; y = s * (1 + pan) * 0.7;
            break; }
        case K_TEXTURE: {
            // granular cloud: overlapping sine / filtered-noise grains on a drifting pitch field
            if (evT.empty() || t >= evT.back()) { const double gap = (0.004 + 0.06 * (1 - dens)) * (0.5 + rng.u()); evT.push_back(t + gap); evA.push_back(t); evP.push_back(pitch * std::pow(2.0, (rng.u() * (1 + 3 * cplx)) + evo * k * (rng.u() - 0.5) * 2)); }
            double s = 0, s2 = 0; const double gl = 0.03 + 0.2 * tex;
            for (size_t g = evA.size() > 40 ? evA.size() - 40 : 0; g < evA.size(); g++) {
                const double a = t - evA[g]; if (a < 0 || a > gl) continue; const double e = std::sin(kPi * a / gl);
                const double v = std::sin(2 * kPi * evP[g] * a + g) * e; (g % 2 ? s2 : s) += v;
            }
            const double bed = f1.run(pk.run(w), 300 + cutBase * (0.3 + 0.7 * (0.5 + 0.5 * std::sin(t * 0.3 + lfo))), 1 + reso * 10, sr, 1) * noiseAmt * 1.5;
            const double e = std::min(1.0, t / 0.4) * std::min(1.0, (T - t) / 0.5);
            x = (s * 0.25 + bed) * e; y = (s2 * 0.25 + bed) * e;
            break; }
        case K_AMBIENCE: {
            double s = 0, s2 = 0;
            if (r.rain || (!r.wind && !r.ocean && !r.fire && !r.thunder)) {   // rain: hiss bed + random drops
                s += f1.run(pk.run(w), 2500 + 6000 * bright, 0.6, sr, 2) * 0.35 * (0.5 + noiseAmt);
                if (rng.u() < (60 + 400 * dens) * dt) { const double dv = rng.b() * 0.6; (dv > 0 ? s : s2) += dv; }
                s2 += s * 0.8;
            }
            if (r.wind) { const double g = 0.5 + 0.5 * std::sin(t * 0.4 + 2 * std::sin(t * 0.13)); const double ns = f2.run(br.run(w) * 4, 250 + 900 * g * (0.5 + bright), 2 + reso * 6, sr, 1) * g; s += ns; s2 += ns * 0.9; }
            if (r.ocean) { const double sw = std::pow(0.5 + 0.5 * std::sin(2 * kPi * t / (5 - 2 * dens)), 2.0); const double ns = f3.run(pk.run(w) * 2, 400 + 2500 * sw * bright, 0.7, sr, 0) * sw; s += ns; s2 += ns; }
            if (r.fire) { const double bed = f4.run(br.run(w) * 3, 400, 0.7, sr, 0) * 0.5; s += bed; s2 += bed; if (rng.u() < (20 + 120 * dens) * dt) holdV = rng.b() * (0.6 + tex * 0.4); holdV *= 0.93; s += holdV; s2 -= holdV * 0.6; }
            if (r.thunder) {   // distant rolling thunder: a few rumbles
                if (evT.empty()) { const int nT = 1 + (int)(T / 4); for (int i = 0; i < nT; i++) { evT.push_back((0.1 + 0.8 * rng.u()) * T); evA.push_back(0.5 + 0.5 * rng.u()); } }
                double th = 0; for (size_t i = 0; i < evT.size(); i++) { const double a = t - evT[i]; if (a > 0) th += evA[i] * envAD(a, 0.08, 1.2 + tailT) * (0.6 + 0.4 * std::sin(a * 9 + i)); }
                const double ns = Svf().run(0, 1, 1, sr, 0); (void)ns; const double rum = br.run(w) * th * 2.2; s += rum; s2 += rum * 0.9;
            }
            const double e = std::min(1.0, t / 0.6) * std::min(1.0, (T - t) / 0.6);
            x = s * e; y = s2 * e;
            break; }
        case K_CREATURE: case K_ROBOT: {
            const bool robot = r.kind == K_ROBOT;
            // source: buzz (glottal-ish saw / pulse) at a wandering pitch; creature adds noise and growl roughness
            const double f0 = pitch * (robot ? std::pow(2.0, std::round(std::sin(t * (1 + 3 * evo)) * 3) / 12.0) : (1 + 0.25 * std::sin(t * (2 + 6 * evo)) + 0.4 * (r.vocal ? std::sin(kPi * k) : 0)) * (1 + 0.08 * rng.b() * tex));
            ph[0] += f0 * dt; const double rough = robot ? 0 : (0.3 + 0.7 * tex) * sq(t * (30 + 40 * tex));
            double src = (robot ? sq(ph[0], 0.3) : saw(ph[0]) * (1 + 0.5 * rough)) * (1 - noiseAmt * 0.5) + w * noiseAmt * (robot ? 0.1 : 0.8);
            // formant trajectory through vowels (a e i o u), faster with evolution
            static const double F[5][3] = {{800, 1150, 2900}, {400, 1600, 2700}, {350, 2300, 3000}, {450, 800, 2830}, {325, 700, 2530}};
            const double vt = k * (2 + 8 * evo) + (robot ? std::floor(t * (3 + 6 * dens)) * 0.37 : 0); const int v0 = (int)vt % 5, v1 = (v0 + 1) % 5; const double fr = robot ? 0 : vt - std::floor(vt);
            const double shift = robot ? 1 : (0.7 + 0.6 * bright) * (r.darkness > 0 ? 0.8 : 1);
            const double q = 6 + reso * 14;
            const double o = f1.run(src, (F[v0][0] * (1 - fr) + F[v1][0] * fr) * shift, q, sr, 1) + 0.7 * f2.run(src, (F[v0][1] * (1 - fr) + F[v1][1] * fr) * shift, q, sr, 1) + 0.4 * f3.run(src, (F[v0][2] * (1 - fr) + F[v1][2] * fr) * shift, q, sr, 1);
            double s = shape(o * 1.5, drive + (robot ? 0.1 : 0.2));
            if (robot) { s = std::round(s * (6 + 20 * (1 - tex))) / (6 + 20 * (1 - tex)); s *= sq(t * (8 + 20 * dens)) > 0 || dens < 0.3 ? 1 : 0.4; }
            const double e = std::min(1.0, t / (0.01 + 0.2 * (1 - trans))) * std::min(1.0, (T - t) / 0.15) * (robot ? 1 : (0.6 + 0.4 * std::sin(kPi * k)));
            x = s * e; y = s * e;
            break; }
        case K_ENGINE: {
            // rpm trajectory: start (spin up), accelerate, shut down; default = steady with a small swell
            const int shp = r.engineShape ? r.engineShape : 2; double rpm;
            if ((shp & 1) && (shp & 4)) rpm = k < 0.2 ? std::pow(k / 0.2, 0.7) * 0.5 : k < 0.75 ? 0.5 + 0.5 * (shp & 2 ? (k - 0.2) / 0.55 : 0.2) : (0.5 + 0.5 * (shp & 2 ? 1 : 0.2)) * std::pow(std::max(0.0, (1 - k) / 0.25), 1.5);
            else if (shp & 1) rpm = std::pow(std::min(1.0, k / 0.4), 0.7) * (shp & 2 ? 0.5 + 0.5 * k : 0.7);
            else if (shp & 4) rpm = std::pow(std::max(0.0, 1 - k), 1.2);
            else rpm = 0.35 + 0.65 * k;
            const double f = pitch * (0.4 + 2.6 * rpm);
            ph[0] += f * dt; ph[1] += f * 2.01 * dt; ph[2] += f * 0.5 * dt;
            const double firing = std::pow(0.5 + 0.5 * sn(ph[2] * 2), 6 - 4 * tex);
            double s = saw(ph[0]) * 0.6 + sq(ph[1], 0.3) * 0.25 * cplx + firing * 0.6;
            s = f1.run(s, 150 + cutBase * (0.3 + 0.7 * rpm), 1 + reso * 4, sr, 0);
            const double whine = sn(ph[3] += f * 9.3 * dt) * 0.12 * rpm * bright;
            const double air = f2.run(w, 500 + 4000 * rpm, 0.8, sr, 1) * noiseAmt * 0.5 * rpm;
            const double e = std::min(1.0, t / 0.05) * std::min(1.0, (T - t) / 0.05) * (0.25 + 0.75 * std::min(1.0, rpm * 1.5));
            x = shape(s + whine + air, drive * 0.8) * e; y = x;
            break; }
        case K_GLITCH: {
            const int cell = (int)(t * gridHz);
            if (cell != lastCell) { lastCell = cell; cellGate = rng.u() < 0.25 + 0.6 * dens ? 1 : 0; holdV = rng.u(); ph[1] = rng.u(); }
            const double f = pitch * std::pow(2.0, std::floor(holdV * (2 + 10 * cplx)) - 2);
            ph[0] += f * dt; double s = holdV < 0.33 ? sq(ph[0], 0.5) : holdV < 0.66 ? saw(ph[0]) : w;
            const double bits = 2 + 10 * (1 - tex); s = std::round(s * bits) / bits;
            const double cellT = t * gridHz - cell; if (r.stutter || dens > 0.6) s *= cellT < 0.6 ? 1 : 0;
            s = f1.run(s, cutBase * (0.5 + holdV), 1 + reso * 8, sr, 0) * cellGate * std::exp(-cellT * (2 + 8 * trans));
            if (r.score[K_BASS] > 0) s = shape(s + sn(ph[2] += pitch * 0.5 * dt) * cellGate * 0.8, 0.4);
            x = shape(s, drive); y = shape(s * (ph[1] > 0.5 ? 1 : 0.6), drive);
            break; }
        case K_CHIP: {
            // arpeggio of square notes: up (power-up) or down, faster with density
            static const int up[8] = {0, 4, 7, 12, 16, 19, 24, 28}; const double rate = 10 + 30 * dens; const int step = std::min(7, (int)(t * rate));
            const bool down = r.falling && !r.rising; const int si = down ? 7 - step : step;
            const double f = pitch * std::pow(2.0, (up[si] + (r.darkness > 0.2 ? (si % 2 ? -1 : 0) : 0)) / 12.0) * (1 + 0.02 * wob);
            ph[0] += f * dt; double s = sq(ph[0], 0.125 + 0.375 * (1 - cplx)) * 0.6 + tri(ph[1] += f * 0.5 * dt) * 0.4 * cplx;
            s = std::round(s * 8) / 8;
            const double e = t * rate < 8 ? envAD(t - std::floor(t * rate) / rate, 0.001, 1.0 / rate) * 0.3 + 0.7 : envAD(t - 8 / rate, 0.001, 0.05 + tailT * 0.4);
            x = y = shape(s, drive * 0.5) * e * 0.8;
            break; }
        case K_BELL: {
            // inharmonic partials (bell / gong ratios), each decaying at its own rate
            static const double ratio[7] = {0.56, 0.92, 1.19, 1.71, 2.0, 2.74, 3.76};
            double s = 0; const int np = 3 + (int)(4 * cplx);
            for (int i = 0; i < np; i++) { ph[i] += pitch * (ratio[i] + var * 0.01 * i) * (1 + 0.003 * wob) * dt; s += sn(ph[i]) * std::exp(-t / (tailT * (1.4 - i * 0.12) + 0.05)) / (1 + i * (1 - bright)); }
            const double strike = f1.run(w, 3000 + 6000 * bright, 0.7, sr, 1) * envAD(t, 0.0005, 0.01 + 0.02 * trans) * (0.3 + trans);
            x = y = shape(s * 0.4 + strike, drive);
            break; }
        case K_DRUM: {
            const std::string& pr = prompt; const std::string lp = lower(pr);
            const bool snare = has(lp, "snare") || has(lp, "clap"), hat = has(lp, "hat"), tom = has(lp, "tom");
            double s;
            if (hat) s = f1.run(w, 7000 + 5000 * bright, 0.8, sr, 2) * envAD(t, 0.0005, 0.03 + 0.25 * r.tail);
            else if (snare) { ph[0] += (pitch * 3 + 120 * std::exp(-t * 30)) * dt; s = sn(ph[0]) * envAD(t, 0.001, 0.08) * 0.6 + f1.run(w, 1500 + 4000 * bright, 0.7, sr, 1) * envAD(t, 0.001, 0.08 + 0.2 * r.tail) * (0.6 + noiseAmt); }
            else { const double f = pitch * (tom ? 2.5 : 1) * (1 + 3 * std::exp(-t * (25 + 30 * trans))); ph[0] += f * dt; s = sn(ph[0]) * envAD(t, 0.001, 0.15 + 0.6 * r.tail) + f2.run(w, 3000, 0.7, sr, 0) * envAD(t, 0.0003, 0.004) * trans; }
            x = y = shape(s, drive);
            break; }
        default: break;
        }
        out.L[(size_t)n] = (float)x; out.R[(size_t)n] = (float)y;
    }
    return out;
}

/// Prompt + controls -> stereo sample. The main archetype, a blended second one when the description mixes ideas,
/// then the space the words describe and a peak level of -1 dBFS.
inline Result render(const std::string& prompt, const Controls& c0) {
    Controls c = c0; c.sampleRate = std::max(8000, std::min(96000, c.sampleRate));
    Recipe r = interpret(prompt);
    if (c.forceKind >= 0 && c.forceKind < K_COUNT) { r.kind = c.forceKind; r.second = -1; r.pitch = pitchFor(r, r.kind); }   // chosen in the Sound type menu
    if (c.pitchSemis != 0) { const double m = std::pow(2.0, c.pitchSemis / 12.0); r.pitchMul *= m; if (r.notePitch > 0) r.notePitch *= m; r.pitch = pitchFor(r, r.kind); }
    c.duration = std::max(0.25, std::min(12.0, r.seconds > 0 ? r.seconds : c.duration));
    Result out = renderLayer(prompt, c, r, r.kind, 0);
    const int sr = c.sampleRate, N = (int)out.L.size();
    if (c.cancel && *c.cancel) { out.L.clear(); out.R.clear(); return out; }
    if (r.second >= 0) {
        Result b = renderLayer(prompt, c, r, r.second, 1);
        double pa = 1e-9, pb = 1e-9; for (int n = 0; n < N; n++) { pa = std::max(pa, (double)std::fabs(out.L[(size_t)n])); pb = std::max(pb, (double)std::fabs(b.L[(size_t)n])); }
        const float g = (float)(r.secondMix * pa / pb);
        for (int n = 0; n < N; n++) { out.L[(size_t)n] += b.L[(size_t)n] * g; out.R[(size_t)n] += b.R[(size_t)n] * g; }
    }
    const double bright = std::max(0.0, std::min(1.0, c.brightness - 0.35 * r.darkness));
    // distance (beyond "near"): air absorption and a little level loss, then more room below
    if (c.distance > 0.35) { const double k = (c.distance - 0.35) / 0.65; Svf a, b; const double fc = 16000 * std::pow(0.08, k);
        for (int n = 0; n < N; n++) { out.L[(size_t)n] = (float)a.run(out.L[(size_t)n], fc, 0.6, sr, 0); out.R[(size_t)n] = (float)b.run(out.R[(size_t)n], fc, 0.6, sr, 0); } }
    // stereo width (mid / side); 0.5 leaves the sound as it is
    if (std::fabs(c.width - 0.5) > 1e-6) { const double sw = c.width * 2;
        for (int n = 0; n < N; n++) { const double m = 0.5 * (out.L[(size_t)n] + out.R[(size_t)n]), s = 0.5 * (out.L[(size_t)n] - out.R[(size_t)n]) * sw; out.L[(size_t)n] = (float)(m + s); out.R[(size_t)n] = (float)(m - s); } }
    if (c.wet >= 0) r.space = std::max(0.0, std::min(1.0, c.wet)); else if (c.distance > 0.35) r.space = std::min(1.0, r.space + (c.distance - 0.35) * 0.8);
    if (r.kind >= K_FIRST_MODEL && c.wet < 0) r.space = std::max(0.0, r.space - 0.15);   // the models carry their own space; keep the default room light
    // space, then peak-normalise to -1 dBFS with a gentle 5 ms fade at both ends
    reverb(out.L, out.R, sr, 0.3 + 0.7 * r.space, r.space * 0.9 + (r.kind == K_PAD || r.kind == K_TEXTURE ? 0.15 : 0), 0.2 + 0.6 * (1 - bright));
    double peak = 0; for (int n = 0; n < N; n++) peak = std::max(peak, (double)std::max(std::fabs(out.L[(size_t)n]), std::fabs(out.R[(size_t)n])));
    const double gain = peak > 1e-9 ? 0.891 / peak : 0; const int fade = std::min(N / 2, (int)(0.005 * sr));
    for (int n = 0; n < N; n++) { double g = gain; if (n < fade) g *= (double)n / fade; if (n >= N - fade) g *= (double)(N - 1 - n) / fade;
        out.L[(size_t)n] = (float)(out.L[(size_t)n] * g); out.R[(size_t)n] = (float)(out.R[(size_t)n] * g);
        if (!std::isfinite(out.L[(size_t)n])) out.L[(size_t)n] = 0; if (!std::isfinite(out.R[(size_t)n])) out.R[(size_t)n] = 0; }
    if (c.reverse) { std::reverse(out.L.begin(), out.L.end()); std::reverse(out.R.begin(), out.R.end()); }
    return out;
}

}} // namespace vv::sd
