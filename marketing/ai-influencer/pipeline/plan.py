"""Plan video concepts with Claude: hook, script, shots, caption, hashtags."""
from __future__ import annotations

import json

import anthropic

SHOT_SCHEMA = {
    "type": "object",
    "properties": {
        "camera": {"type": "string", "enum": ["propped_phone", "handheld_selfie", "fixed_wide"]},
        "image_prompt": {"type": "string", "description": "Phone-camera still of the persona for this shot, vertical 9:16."},
        "motion_prompt": {"type": "string", "description": "ONE action, fixed camera, subtle movement."},
        "app_recording": {"type": "string", "description": "app_demo only: filename from available_app_recordings, else empty."},
    },
    "required": ["camera", "image_prompt", "motion_prompt", "app_recording"],
    "additionalProperties": False,
}

VIDEO_SCHEMA = {
    "type": "object",
    "properties": {
        "slug": {"type": "string", "description": "kebab-case id, max 6 words"},
        "format": {"type": "string", "enum": ["talking_head", "broll_voiceover", "app_demo"]},
        "angle": {"type": "string", "enum": ["problem_first", "demo_first", "detail_first", "question_first"]},
        "pillar": {"type": "string"},
        "hooks": {"type": "array", "items": {"type": "string"},
                  "description": "Exactly 2 on-screen hook variants (max 8 words each), different angles, for A/B testing."},
        "script": {"type": "string", "description": "Exact words spoken. 45-60 words (20-30s)."},
        "claims_to_verify": {"type": "array", "items": {"type": "string"},
                             "description": "Any factual claim in the script a human should check. Empty if none."},
        "shots": {"type": "array", "items": SHOT_SCHEMA},
        "caption": {"type": "string"},
        "hashtags": {"type": "array", "items": {"type": "string"}},
        "mentions_sweatmark": {"type": "boolean"},
    },
    "required": ["slug", "format", "angle", "pillar", "hooks", "script", "claims_to_verify", "shots", "caption", "hashtags", "mentions_sweatmark"],
    "additionalProperties": False,
}

PLAN_SCHEMA = {
    "type": "object",
    "properties": {"videos": {"type": "array", "items": VIDEO_SCHEMA}},
    "required": ["videos"],
    "additionalProperties": False,
}

SYSTEM = """You write short-form vertical videos (TikTok / Instagram Reels) for an openly AI fitness creator.
The goal is genuine audience growth: one useful, specific idea per video, said like a friend explaining it.

SCRIPT
- 45-60 spoken words (20-30s). Open with the useful idea immediately. One concrete demonstration or tip, one low-pressure ending.
- Contractions, everyday words, short sentences; one sentence may be a fragment. No "um" sprinkling.
- Banned: "game-changer", "revolutionary", "you NEED this", ad slogans, hype, repeated benefits.
- The persona is fictional and AI. NEVER invent lived experience, results or history ("I've done this for 2 years",
  "I added 20kg", "this fixed my back"). Use demo language instead ("here's how", "try this", "watch the hips here").
- No invented stats, studies, prices, offers or testimonials. List any factual claim in claims_to_verify.
- No hashtags/emojis/stage directions inside the script.
- hooks: 2 variants with different openings (problem-first "Still [friction]?", demo-first "Here's how [action] works",
  detail-first "This is the part to look at: [detail]", question-first). Everything else stays identical between them.

SHOTS (each shot = one still, then one animated clip)
- Pick ONE camera per shot: propped_phone (phone propped at eye level, chest-up, a little headroom) or handheld_selfie
  (arm's length, arm partly visible at lower edge) or fixed_wide (phone propped on the floor/bench filming a full-body
  exercise). Never mix two setups in one shot.
- Every image_prompt starts with look.trigger_word, then look.description and wardrobe (identical across shots), then:
  "ordinary front-facing phone camera, natural pores, subtle peach fuzz, slight facial asymmetry, a few flyaway hairs,
  relaxed shoulders", one clear light direction (e.g. soft daylight from a window on camera-left), and exactly two
  lived-in background details (e.g. a water bottle and a towel on the bench) with visible depth. Everyday phone
  sharpness, ordinary colour. NEVER use: flawless, stunning, cinematic, beauty lighting, glamour, model, 8k, hyperreal.
- motion_prompt: one continuous shot, ONE action only, camera fixed, subtle unhurried movement, background and light
  stable, end in a stable pose for a clean edit. Never combine talking + exercise + camera move.
- talking_head: exactly 1 propped_phone or handheld_selfie shot; "a candid pause before speaking, hands resting below
  the frame" in the image_prompt.
- broll_voiceover: 3-4 shots of the persona training (fixed_wide for full exercises), no talking to camera.
- app_demo: only when persona.sweatmark.phase is 2 and available_app_recordings is non-empty. Shot 1 is a talking
  presenter (propped_phone); shot 2 sets app_recording to one listed file (real screen footage, never generated UI);
  its image_prompt/motion_prompt are ignored. Script narrates exactly the steps visible in that recording.
- app_recording is "" for every shot that is not an app_demo screen shot.

CAPTION / BRAND
- Caption ends with a short AI disclosure, e.g. "(AI creator 🤖)". 3-6 lowercase hashtags, no '#'.
- SweatMark: if persona.sweatmark.phase is 1, never mention it; mentions_sweatmark false.
  In phase 2, mention it naturally in about mention_rate_phase2 of videos; those captions must include "#ad".
- Don't repeat topics listed under recent_topics."""


def plan_videos(persona: dict, cfg: dict, recent_topics: list[str], formats: list[str],
                app_recordings: list[str]) -> list[dict]:
    client = anthropic.Anthropic()
    user = (
        f"persona_bible:\n{json.dumps(persona, indent=2)}\n\n"
        f"recent_topics: {json.dumps(recent_topics[-40:])}\n\n"
        f"available_app_recordings: {json.dumps(app_recordings)}\n\n"
        f"Plan {len(formats)} videos with these formats, in order: {json.dumps(formats)}."
    )
    with client.beta.messages.stream(
        model=cfg["planner"]["model"],
        max_tokens=64000,
        betas=["server-side-fallback-2026-07-01"],
        fallbacks="default",
        thinking={"type": "adaptive"},
        output_config={"effort": cfg["planner"].get("effort", "high"),
                       "format": {"type": "json_schema", "schema": PLAN_SCHEMA}},
        system=SYSTEM,
        messages=[{"role": "user", "content": user}],
    ) as stream:
        msg = stream.get_final_message()

    if msg.stop_reason == "refusal":
        raise RuntimeError(f"Planner declined: {msg.stop_details}")
    if msg.stop_reason == "max_tokens":
        raise RuntimeError("Planner hit max_tokens; lower videos_per_run.")
    text = next(b.text for b in msg.content if b.type == "text")
    return json.loads(text)["videos"]


def dry_run_plan(formats: list[str]) -> list[dict]:
    """Deterministic plan used when no API keys are set (for testing the pipeline)."""
    out = []
    for i, fmt in enumerate(formats):
        shots = 1 if fmt == "talking_head" else 3
        out.append({
            "slug": f"dry-run-{i}-{fmt.replace('_', '-')}",
            "format": fmt,
            "angle": "problem_first",
            "pillar": "Progressive overload made simple",
            "hooks": ["Still guessing your weights?", "Here's how overload actually works"],
            "script": ("Can't remember what you lifted last week? Then you're not progressing. You're visiting. "
                       "Here's the fix. Write down every set. Next session, beat one number. One rep or a little more weight. "
                       "That's it. Boring. Works."),
            "claims_to_verify": [],
            "shots": [{"camera": "propped_phone", "image_prompt": f"ARI_PERSON test shot {s}",
                       "motion_prompt": "small nod", "app_recording": ""} for s in range(shots)],
            "caption": "The boring secret to getting stronger. (AI creator 🤖)",
            "hashtags": ["gymtok", "progressiveoverload", "strengthtraining"],
            "mentions_sweatmark": False,
        })
    return out
