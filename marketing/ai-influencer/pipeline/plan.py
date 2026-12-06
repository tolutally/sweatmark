"""Plan video concepts with Claude: hook, script, shots, caption, hashtags."""
from __future__ import annotations

import json

import anthropic

SHOT_SCHEMA = {
    "type": "object",
    "properties": {
        "image_prompt": {"type": "string", "description": "Photoreal still of the persona for this shot, vertical 9:16."},
        "motion_prompt": {"type": "string", "description": "What moves in the clip (camera + action), one sentence."},
    },
    "required": ["image_prompt", "motion_prompt"],
    "additionalProperties": False,
}

VIDEO_SCHEMA = {
    "type": "object",
    "properties": {
        "slug": {"type": "string", "description": "kebab-case id, max 6 words"},
        "format": {"type": "string", "enum": ["talking_head", "broll_voiceover"]},
        "pillar": {"type": "string"},
        "hook": {"type": "string", "description": "On-screen text for the first 2 seconds, max 8 words."},
        "script": {"type": "string", "description": "Exact words spoken. 60-110 words (20-40s)."},
        "shots": {"type": "array", "items": SHOT_SCHEMA},
        "caption": {"type": "string"},
        "hashtags": {"type": "array", "items": {"type": "string"}},
        "mentions_sweatmark": {"type": "boolean"},
    },
    "required": ["slug", "format", "pillar", "hook", "script", "shots", "caption", "hashtags", "mentions_sweatmark"],
    "additionalProperties": False,
}

PLAN_SCHEMA = {
    "type": "object",
    "properties": {"videos": {"type": "array", "items": VIDEO_SCHEMA}},
    "required": ["videos"],
    "additionalProperties": False,
}

SYSTEM = """You write short-form vertical videos (TikTok / Instagram Reels) for an openly AI fitness creator.
The goal is genuine audience growth: useful, specific, watchable content with a strong hook in the first 2 seconds.

Rules:
- Follow the persona bible exactly (voice, look, rules, pillars). Keep the persona's look identical in every image_prompt:
  start every image_prompt with the look.trigger_word, then the look.description, wardrobe, location, pose, lighting.
  Image prompts must look like an iPhone photo (natural light, slight grain), not a glossy render.
- talking_head videos have exactly 1 shot (persona facing camera, chest-up, mouth closed, neutral expression).
- broll_voiceover videos have 3-4 shots of the persona training or in the gym, no talking to camera.
- Scripts sound spoken, not written. No hashtags or emojis inside the script.
- Never claim the persona is human. The caption ends with a short AI disclosure, e.g. "(AI creator 🤖)".
- SweatMark: if persona.sweatmark.phase is 1, never mention it and set mentions_sweatmark false.
  In phase 2, mention it naturally in about mention_rate_phase2 of videos; those captions must include "#ad".
- Don't repeat topics listed under recent_topics.
- 3-6 hashtags, lowercase, no '#' prefix."""


def plan_videos(persona: dict, cfg: dict, recent_topics: list[str], formats: list[str]) -> list[dict]:
    client = anthropic.Anthropic()
    user = (
        f"persona_bible:\n{json.dumps(persona, indent=2)}\n\n"
        f"recent_topics: {json.dumps(recent_topics[-40:])}\n\n"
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
            "pillar": "Progressive overload made simple",
            "hook": "Stop guessing your weights",
            "script": ("If you can't remember what you lifted last week, you're not progressing, you're just visiting. "
                       "Write down every set. Next session, beat one number. That's it. That's the whole secret."),
            "shots": [{"image_prompt": f"ARI_PERSON test shot {s}", "motion_prompt": "slow push in"} for s in range(shots)],
            "caption": "The boring secret to getting stronger. (AI creator 🤖)",
            "hashtags": ["gymtok", "progressiveoverload", "strengthtraining"],
            "mentions_sweatmark": False,
        })
    return out
