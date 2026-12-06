# SweatMark AI influencer pipeline

This pipeline auto-generates short vertical videos (TikTok and IG Reels) for an openly AI fitness creator. The goal is to build an audience first and introduce SweatMark later.

```
persona.yaml ──► Claude plans scripts ──► ElevenLabs voice ──► fal.ai stills (face LoRA)
                                                            ├─► talking_head: lip-sync video
                                                            └─► broll_voiceover: image→video clips
                                                            └─► app_demo (phase 2): presenter + REAL app screen recording
                         ffmpeg: 9:16 cut + captions + "AI-generated" label, 2 hook variants (final_a / final_b)
                         Claude QC: checks stills + frames for face drift, hands, form, captions → meta.json
                                      ──► output/<date>_<slug>/  (needs_review)
                                      ──► you review → approve (pick hook a/b) → publish (Upload-Post → TikTok + IG)
```

## Recommended tools

| Step | Tool | Why | Rough cost |
|---|---|---|---|
| Scripts and planning | **Claude API** (`claude-opus-5-5`) | Strong at hooks and short-form scripts, and returns structured JSON | ~$0.05 per batch |
| Consistent face | **fal.ai Flux LoRA training** (`fal-ai/flux-lora-fast-training`) | Train once on 15–30 images and the face stays the same in every shot | ~$2–5, one time |
| Stills | **fal.ai Flux + LoRA** | Photoreal, same face, cheap | ~$0.03 per image |
| Image → video | **Kling 2.5 Turbo Pro** (default) via fal; step up to **Kling 3.0 Pro**, **Seedance 2.0** or **Veo 3.1** for hero posts | Best realism per dollar for body motion in the gym | $0.35–1.00 per 5 s clip |
| Talking head | **VEED Fabric 1.0** via fal (default); alternatives are HeyGen Avatar IV or Hedra | One image plus audio gives a lip-synced talking video | ~$0.08–0.15 per second |
| Voice | **ElevenLabs** (Creator plan) | Natural voice, and returns word timings for captions | ~$22/month |
| Assembly | **ffmpeg** (free, already in the pipeline) | Captions, hook text, AI label, 1080×1920 | free |
| Posting | **Upload-Post** (one API for TikTok and IG); alternatives are Ayrshare or Blotato | Saves you from TikTok/Meta app review | ~$16–40/month |
| Scheduling | **GitHub Actions** (included) | Generates drafts daily | free tier |

**Budget:** At 2 videos/day (half talking head, half b-roll), expect about **$60–150/month** in generation costs plus about $40–60/month in subscriptions. Models and prices change often, so verify endpoints and prices on [fal.ai/models](https://fal.ai/models) and edit `config.yaml`. Every model ID lives in that file, not in the code.

## One-time setup

1. **Finalise the persona.** Edit `persona/persona.yaml` (handle, look, voice, pillars). Check that the handle is free on both platforms.
2. **Create the face.**
   - Generate about 30 candidate portraits from the `look.description`.
   - Pick 15–30 that look like the same person (different angles, outfits and lighting), and put them in `persona/reference/`.
   - Zip them and train a LoRA with `fal-ai/flux-lora-fast-training`, using trigger word `ARI_PERSON`.
   - Paste the resulting LoRA URL into `config.yaml → images.lora_url`.
3. **Create the voice.** Use ElevenLabs Voice Design, then paste the voice ID into `persona.yaml → voice.elevenlabs_voice_id`.
4. **Add the keys.** Locally, export them in your shell; in GitHub, add them under repo → Settings → Secrets → Actions:
   - `ANTHROPIC_API_KEY` (locally, `ant auth login` also works)
   - `FAL_KEY`
   - `ELEVENLABS_API_KEY`
   - `UPLOAD_POST_API_KEY` (only needed for publishing)
5. **Create the accounts.** Make IG a Creator account. Write "AI creator" in both bios. In Upload-Post, connect TikTok and IG to one profile and put that profile name in `config.yaml → publish.user`.

## Daily use

```bash
cd marketing/ai-influencer
pip install -r requirements.txt          # plus ffmpeg on your PATH
python run.py generate --dry-run         # free test: placeholder media, checks the plumbing
python run.py generate                   # real run: config.planner.videos_per_run videos
# watch output/*/final_a.mp4 + final_b.mp4, read meta.json (qc), then:
python run.py approve <slug> --variant a   # or b: which hook to post
python run.py publish                    # needs publish.enabled: true in config.yaml
```

The GitHub Action (`.github/workflows/ai-influencer-daily.yml`) runs `generate` every day and attaches the drafts to the run as an artifact. It never posts. A person watches every video before it goes out.

## What came from the TRAQ AI UGC kit

The planner and QC prompts follow the kit (`traq-ai-ugc-kit.txt`):

- **Realistic stills:** prompts read like an ordinary phone camera:
  - natural pores, slight asymmetry and flyaway hairs
  - one window-light direction
  - exactly two lived-in background details
  - one camera setup per shot (propped phone, handheld selfie or fixed wide)

  Glossy words ("cinematic", "flawless", "beauty lighting") are banned.
- **Motion:** one action per clip, fixed camera, subtle movement, ending on a stable pose.
- **Scripts:** 45–60 words (20–30 s), spoken style, no hype words. Unverified claims are listed in `claims_to_verify`.
- **No fake lived experience:** the persona demonstrates ("here's how"). It never says "I've done this for years" and never shares results.
- **Hook A/B:** each video is exported twice with two hooks, and everything else stays identical. Post one, then try the other later and compare watch time and follows, not just views.
- **App demos use real screen recordings,** never generated UI. Drop `.mp4`/`.mov` recordings of one SweatMark task each into `persona/app_recordings/` (e.g. `log-a-set.mp4`, `weekly-streak.mp4`). They're only used in phase 2.
- **Automatic diagnosis:** Claude reviews every render and writes the top 3 issues into `meta.json`, each with the smallest fix and a replacement prompt.

## Review checklist (before `approve`)

- [ ] Same face, hair, outfit and room across cuts. Hands and contact shadows hold up at normal speed and when paused.
- [ ] Exercise form is correct. Bad form gets roasted in fitness comments, so regenerate it.
- [ ] Voice and mouth timing match, with no clipped words. Captions match the speech.
- [ ] The opening says something specific, and there's one ending/CTA.
- [ ] No invented experiences, results, stats, prices or testimonials (check `claims_to_verify` and `qc` in `meta.json`).
- [ ] The "AI-generated" label is visible. Watch on a phone with sound on and off.

## Rules to keep the accounts alive

- **Label everything as AI.** TikTok and Instagram require photorealistic AI content to be labelled. Unlabelled accounts get posts removed, reach suppressed or the account banned. The pipeline does three things:
  - burns an "AI-generated" tag into every video
  - adds "(AI creator 🤖)" to every caption
  - asks the platform to set its AI label

  Also say "AI creator" in the bio.
- **Introducing SweatMark** (`persona.yaml → sweatmark.phase: 2`): posts that mention the app need paid-partnership disclosure (`#ad` plus the platform's branded-content toggle). US FTC rules apply even when you own both the account and the app.
- No fake testimonials, before/after bodies, medical claims or invented stats. The planner is told this; check it again in review.
- **Warm up new accounts** before posting daily. For the first week, post manually and engage with other accounts for 10–15 minutes a day.

## Growth plan

| Weeks | SweatMark phase | What to do |
|---|---|---|
| 1–2 | 1 | 1 post/day. Test both formats and all five pillars, then double down on whatever gets more than 50% watch-through. |
| 3–8 | 1 | 2 posts/day. Reply to comments in character (still disclosed as AI). Start a recurring series, e.g. "Log it or it didn't happen". |
| 9+ | 2 | Soft SweatMark intro with the `app_demo` format: presenter plus a real screen recording of one task. Use `#ad` and the branded-content toggle, on at most 20% of posts. |
