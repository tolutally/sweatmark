#!/usr/bin/env python3
"""AI influencer content pipeline.

  python run.py generate            # plan + render config.planner.videos_per_run videos into output/
  python run.py generate --dry-run  # same, with no API calls (placeholder media) to test the plumbing
  python run.py approve <slug> --variant b   # mark a reviewed video (and its hook version) approved
  python run.py publish             # post every approved video (needs publish.enabled: true)

Keys (env vars): ANTHROPIC_API_KEY, FAL_KEY, ELEVENLABS_API_KEY, UPLOAD_POST_API_KEY (publish only).
"""
from __future__ import annotations

import argparse
import datetime as dt
import json
import random
import sys
from pathlib import Path

import yaml

from pipeline import providers as P
from pipeline.assemble import assemble, write_ass
from pipeline.plan import dry_run_plan, plan_videos

ROOT = Path(__file__).resolve().parent
OUT = ROOT / "output"
HISTORY = ROOT / "history.json"   # committed: topics already used, so the planner doesn't repeat itself
RECORDINGS = ROOT / "persona" / "app_recordings"   # real SweatMark screen recordings (phase 2)


def load():
    cfg = yaml.safe_load((ROOT / "config.yaml").read_text())
    persona = yaml.safe_load((ROOT / "persona" / "persona.yaml").read_text())
    return cfg, persona


def app_recordings() -> list[str]:
    return sorted(p.name for p in RECORDINGS.glob("*.mp4")) + sorted(p.name for p in RECORDINGS.glob("*.mov"))


def pick_formats(cfg: dict, persona: dict, n: int) -> list[str]:
    fmts = dict(cfg["formats"])
    if persona["sweatmark"]["phase"] < 2 or not app_recordings():
        fmts.pop("app_demo", None)   # app demos need phase 2 + a real screen recording
    names, weights = zip(*fmts.items())
    return random.choices(names, weights=weights, k=n)


def render(video: dict, cfg: dict, persona: dict, dry: bool) -> Path:
    a = cfg["assembly"]
    w, h = a["width"], a["height"]
    d = OUT / f"{dt.date.today():%Y-%m-%d}_{video['slug']}"
    d.mkdir(parents=True, exist_ok=True)
    fal = None if dry else P.Fal(cfg)

    # 1. voiceover + word timings
    if dry:
        audio, words = P.dry_tts(video["script"], d / "voice.mp3")
    else:
        audio, words = P.elevenlabs_tts(video["script"], persona["voice"]["elevenlabs_voice_id"],
                                         cfg["voice"]["model_id"], d / "voice.mp3", cfg["voice"].get("settings"))

    # 2. stills of the persona -> 3. moving clips
    clips = []
    for i, shot in enumerate(video["shots"]):
        img = d / f"shot{i}.jpg"
        clip = d / f"clip{i}.mp4"
        if shot.get("app_recording"):
            clip = RECORDINGS / shot["app_recording"]   # real screen footage, never generated UI
            if not clip.exists():
                raise FileNotFoundError(clip)
        elif dry:
            P.dry_image(img, w, h, f"shot {i}")
            P.dry_video(clip, cfg["video"]["clip_seconds"], w, h, f"{video['format']} {i}")
        else:
            fal.image(shot["image_prompt"], img)
            if video["format"] == "talking_head":   # one shot, lip-synced to the whole voiceover
                fal.lipsync(img, audio, clip)
            else:
                fal.image_to_video(img, shot["motion_prompt"], clip)
        clips.append(clip)
        print(f"   shot {i + 1}/{len(video['shots'])} done")

    # 4. captions + AI label, 5. final cut: one export per hook variant, everything else identical (A/B test)
    for tag, hook in zip("ab", video["hooks"][:2]):
        ass = write_ass(words, hook, a["ai_label_text"], d / f"captions_{tag}.ass", w, h)
        assemble(clips, audio, ass, d / f"final_{tag}.mp4", w, h, a["fps"])

    meta = {**video, "status": "needs_review", "dry_run": dry}
    # 6. automatic first-pass review (a human still watches before approving)
    if not dry and cfg.get("qc", {}).get("enabled", True):
        from pipeline.qc import review
        meta["qc"] = review(d, video, cfg["planner"]["model"])
        print(f"   QC: {meta['qc']['verdict']} ({len(meta['qc']['issues'])} issues)")
    (d / "meta.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False))
    return d


def cmd_generate(args):
    cfg, persona = load()
    history = json.loads(HISTORY.read_text()) if HISTORY.exists() else []
    n = args.count or cfg["planner"]["videos_per_run"]
    formats = pick_formats(cfg, persona, n)
    print(f"Planning {n} videos: {formats}")
    videos = dry_run_plan(formats) if args.dry_run else plan_videos(persona, cfg, [h["topic"] for h in history], formats,
                                                                     app_recordings())
    for v in videos:
        print(f"-> {v['slug']} ({v['format']}): {v['hooks'][0]} | {v['hooks'][-1]}")
        d = render(v, cfg, persona, args.dry_run)
        print(f"   ready for review: {d}/final_a.mp4 and final_b.mp4")
        if not args.dry_run:
            history.append({"date": f"{dt.date.today()}", "topic": f"{v['pillar']}: {v['hooks'][0]}", "slug": v["slug"]})
    if not args.dry_run:
        HISTORY.write_text(json.dumps(history, indent=2))


def cmd_approve(args):
    for m in OUT.glob(f"*{args.slug}*/meta.json"):
        meta = json.loads(m.read_text())
        meta["status"] = "approved"
        meta["variant"] = args.variant
        m.write_text(json.dumps(meta, indent=2, ensure_ascii=False))
        print(f"approved {m.parent.name} (hook {args.variant})")


def cmd_publish(args):
    cfg, _ = load()
    if not cfg["publish"]["enabled"]:
        sys.exit("publish.enabled is false in config.yaml")
    from pipeline.publish import publish
    for m in sorted(OUT.glob("*/meta.json")):
        if json.loads(m.read_text()).get("status") == "approved":
            print(m.parent.name, publish(m.parent, cfg))


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="cmd", required=True)
    g = sub.add_parser("generate")
    g.add_argument("--dry-run", action="store_true")
    g.add_argument("--count", type=int)
    g.set_defaults(fn=cmd_generate)
    a = sub.add_parser("approve")
    a.add_argument("slug")
    a.add_argument("--variant", choices=["a", "b"], default="a", help="which hook version to post")
    a.set_defaults(fn=cmd_approve)
    sub.add_parser("publish").set_defaults(fn=cmd_publish)
    args = ap.parse_args()
    args.fn(args)


if __name__ == "__main__":
    main()
