╔══════════════════════════════════════════════════════════════════════════╗
║            AURORA  PRIME  —  Vivid Ultra   (v1.0)                          ║
║   Ultra-realistic · vivid & dreamy · optimised for 100 FPS+               ║
║   A personal custom build on Photon Shaders by SixthSurge                 ║
╚══════════════════════════════════════════════════════════════════════════╝

────────────────────────────────────────────────────────────────────────────
1. INSTALL  (takes 2 minutes)
────────────────────────────────────────────────────────────────────────────
You need a shader loader. Use IRIS (strongly recommended — colored lighting
and best performance need Iris).

  1. Install Fabric (or your launcher's mod loader) for your Minecraft version.
     Supported: Minecraft 1.20.x  →  1.21.x  →  26.1 / 26.2 / 26.3.
  2. Install IRIS + SODIUM for that version:
       • Iris:   https://irisshaders.dev/download   (also installs Sodium)
     (OptiFine works too, but colored lighting will be disabled.)
  3. Put THIS .zip file (do NOT unzip it) into:
       .minecraft/shaderpacks/
  4. In Minecraft: Options → Video Settings → Shader Packs → select
       "AuroraPrime-VividUltra-v1.0"  →  Done.

────────────────────────────────────────────────────────────────────────────
2. FOR THE FULL "ULTRA REALISTIC" LOOK — add a PBR resource pack
────────────────────────────────────────────────────────────────────────────
Aurora Prime has normal/specular mapping + POM turned ON. To actually SEE 3D
bumps, real metals and glowing surfaces you need a labPBR resource pack, e.g.:
   • Pulchra Revisited, Vanillaccurate, or Patrix (labPBR).
Load it ABOVE the shader. Without one the world still looks great — just flatter.

────────────────────────────────────────────────────────────────────────────
3. THE ONE DIAL YOU'LL ACTUALLY USE  →  performance ⇄ sharpness
────────────────────────────────────────────────────────────────────────────
Temporal upscaling (TAAU) is ON by default — this is what buys you 100 FPS+ at
ultra. In-game: Shader Packs → (select pack) → Settings → Post Processing.

   TAAU_RENDER_SCALE  (default 0.75)
     • Lower  (0.65) = MORE FPS, slightly softer.
     • Higher (0.85–1.0) = sharper/native, fewer FPS.
   If your 5050 has FPS to spare and you want max crispness, turn TAAU OFF.

Other quick FPS wins if a scene dips below 100:
   • Lighting → Colored Lights → VOXEL_VOLUME_SIZE : 128 → 96   (saves VRAM)
   • Fog → VL (volumetric light): lower steps, or off
   • Sky → Clouds: drop a cloud layer / lower steps
   • Shadows → shadowMapResolution 2048 → 1536
   • Post → Depth of Field / Motion Blur: off (taste)

────────────────────────────────────────────────────────────────────────────
4. WHAT AURORA PRIME CHANGED vs stock Photon  (so you can tweak to taste)
────────────────────────────────────────────────────────────────────────────
Realism stack turned ON by default:
   Colored voxel lighting (GI) · colored volumetric light shafts · water caustics
   · block-entity shadows · labPBR normal + specular mapping · POM.
Vivid & dreamy colour grade:
   Saturation +12% · Contrast +6% · warm-highlight / teal-shadow cinematic split
   · sky saturation boost 1.00→1.35 · bloom 1.00→1.20 · bloomy fog 1.0→1.15.
Softer, dreamier shadows:
   Shadow penumbra scale 1.0 → 1.2.
Optimisation:
   TAAU temporal upscaling ON @ 0.75 · CAS sharpening 0.50 → 0.65.

Every one of these is a normal setting in the in-game menu — nothing is locked.
To reset to pure Photon, set those back to their defaults (listed above).

────────────────────────────────────────────────────────────────────────────
5. HONEST NOTES
────────────────────────────────────────────────────────────────────────────
• 100 FPS+ is very achievable on an RTX 5050 8GB at 1080p with these defaults,
  but real FPS depends on render distance, the scene (big water + many lights =
  heavier), other mods, and your resource pack resolution. If you run high render
  distance or 1440p+, use the dials in section 3.
• This is a tuned Photon, not a from-scratch "new engine". It looks this good
  because Photon is one of the best shaders ever made — we aimed it at your taste
  and your GPU. The next step to make it truly "yours" is iterating the grade with
  real screenshots (see below).

────────────────────────────────────────────────────────────────────────────
6. LET'S MAKE IT PERFECT
────────────────────────────────────────────────────────────────────────────
Load it, take screenshots in a few places (sunrise, forest, water, night, cave),
and send them back. Tell me what you want MORE / LESS of — warmer, more glow,
punchier colour, softer, sharper, more FPS — and I'll retune and ship v1.1.

Credit: Photon Shaders © SixthSurge — see NOTICE.txt and LICENSE.
