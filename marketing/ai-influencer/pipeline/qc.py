"""Automatic first-pass review of a rendered video, based on the kit's "diagnose one weak result" step
and its before-export checklist. It flags problems; a human still makes the final call."""
from __future__ import annotations

import base64
import json
import subprocess
from pathlib import Path

import anthropic

from .assemble import duration

QC_SCHEMA = {
    "type": "object",
    "properties": {
        "verdict": {"type": "string", "enum": ["looks_good", "fix_then_post", "regenerate"]},
        "issues": {
            "type": "array",
            "description": "Most distracting first, max 3.",
            "items": {
                "type": "object",
                "properties": {
                    "area": {"type": "string", "enum": ["face_consistency", "skin_texture", "hands", "body_or_form",
                                                        "lighting_continuity", "captions", "framing", "script", "other"]},
                    "problem": {"type": "string"},
                    "shot_index": {"type": "integer"},
                    "smallest_fix": {"type": "string",
                                     "description": "edit the still / simplify motion / shorten line / swap to b-roll"},
                    "replacement_prompt": {"type": "string", "description": "Changes only the failing variable."},
                },
                "required": ["area", "problem", "shot_index", "smallest_fix", "replacement_prompt"],
                "additionalProperties": False,
            },
        },
        "cannot_judge": {"type": "array", "items": {"type": "string"},
                         "description": "Things stills can't show, e.g. lip sync timing, audio."},
    },
    "required": ["verdict", "issues", "cannot_judge"],
    "additionalProperties": False,
}

PROMPT = """Review this AI-generated vertical fitness video for an openly AI creator. You get the shot stills (the
approved first frames) and frames sampled from the finished edit, plus the plan.

Check: the same face/hair/outfit across all shots; natural skin (no waxy/plastic look); hands and fingers;
believable exercise form and body proportions (bad form is a real problem in fitness content); lighting continuity;
captions readable and clear of the face; framing; and that the script makes no invented personal results,
testimonials, stats, or medical claims. The "AI-generated" label must be visible.

Separate visible defects from what you cannot judge from stills. Rank at most 3 issues. Never promise a prompt
guarantees a fix. verdict: looks_good if nothing would distract a viewer at normal speed."""


def _frames(video: Path, n: int = 6) -> list[bytes]:
    total = duration(video)
    out = []
    for i in range(n):
        t = total * (i + 0.5) / n
        png = subprocess.run(["ffmpeg", "-v", "error", "-ss", f"{t:.2f}", "-i", str(video), "-frames:v", "1",
                              "-vf", "scale=540:-1", "-f", "image2", "-c:v", "mjpeg", "-"],
                             check=True, capture_output=True).stdout
        out.append(png)
    return out


def _img(data: bytes) -> dict:
    return {"type": "image", "source": {"type": "base64", "media_type": "image/jpeg",
                                        "data": base64.b64encode(data).decode()}}


def review(video_dir: Path, video: dict, model: str) -> dict:
    content: list[dict] = [{"type": "text", "text": PROMPT + "\n\nPlan:\n" + json.dumps(video, indent=2)}]
    for i, shot in enumerate(sorted(video_dir.glob("shot*.jpg"))):
        content += [{"type": "text", "text": f"Shot still {i}:"}, _img(shot.read_bytes())]
    for i, fr in enumerate(_frames(video_dir / "final_a.mp4")):
        content += [{"type": "text", "text": f"Edit frame {i}:"}, _img(fr)]

    client = anthropic.Anthropic()
    with client.beta.messages.stream(
        model=model,
        max_tokens=32000,
        betas=["server-side-fallback-2026-07-01"],
        fallbacks="default",
        thinking={"type": "adaptive"},
        output_config={"effort": "medium", "format": {"type": "json_schema", "schema": QC_SCHEMA}},
        messages=[{"role": "user", "content": content}],
    ) as stream:
        msg = stream.get_final_message()
    if msg.stop_reason in ("refusal", "max_tokens"):
        return {"verdict": "regenerate", "issues": [], "cannot_judge": [f"QC stopped: {msg.stop_reason}"]}
    return json.loads(next(b.text for b in msg.content if b.type == "text"))
