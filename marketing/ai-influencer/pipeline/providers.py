"""Thin wrappers around the generation services. Each has a dry-run twin built on ffmpeg."""
from __future__ import annotations

import base64
import os
import subprocess
from pathlib import Path

import requests


def _download(url: str, dest: Path) -> Path:
    r = requests.get(url, timeout=300)
    r.raise_for_status()
    dest.write_bytes(r.content)
    return dest


def _first_url(result: dict, *keys: str) -> str:
    """fal endpoints return {'images':[{'url':..}]} or {'video':{'url':..}}; find the url."""
    for k in keys:
        v = result.get(k)
        if isinstance(v, list) and v:
            v = v[0]
        if isinstance(v, dict) and "url" in v:
            return v["url"]
    raise RuntimeError(f"No url in fal result keys {list(result)}")


# ---------- fal.ai (images, image->video, lipsync) ----------

class Fal:
    def __init__(self, cfg: dict):
        import fal_client  # imported lazily so dry runs need no key
        self.fal = fal_client
        self.cfg = cfg

    def upload(self, path: Path) -> str:
        return self.fal.upload_file(str(path))

    def image(self, prompt: str, dest: Path) -> Path:
        c = self.cfg["images"]
        args = {"prompt": prompt, "image_size": c["image_size"], "num_images": 1,
                "output_format": "jpeg", "enable_safety_checker": True}
        if c.get("lora_url"):
            args["loras"] = [{"path": c["lora_url"], "scale": c.get("lora_scale", 1.0)}]
        res = self.fal.subscribe(c["endpoint"], arguments=args)
        return _download(_first_url(res, "images", "image"), dest)

    def image_to_video(self, image: Path, motion_prompt: str, dest: Path) -> Path:
        c = self.cfg["video"]
        args = {"prompt": motion_prompt, c["i2v_image_field"]: self.upload(image),
                "duration": str(c["clip_seconds"]), "aspect_ratio": "9:16"}
        res = self.fal.subscribe(c["i2v_endpoint"], arguments=args)
        return _download(_first_url(res, "video"), dest)

    def lipsync(self, image: Path, audio: Path, dest: Path) -> Path:
        c = self.cfg["video"]
        args = {c["lipsync_image_field"]: self.upload(image),
                c["lipsync_audio_field"]: self.upload(audio), **c.get("lipsync_extra", {})}
        res = self.fal.subscribe(c["lipsync_endpoint"], arguments=args)
        return _download(_first_url(res, "video"), dest)


# ---------- ElevenLabs (voice + word timings for captions) ----------

def elevenlabs_tts(text: str, voice_id: str, model_id: str, dest: Path, settings: dict | None = None) -> tuple[Path, list[tuple[str, float, float]]]:
    """Returns the mp3 path and a list of (word, start_s, end_s)."""
    r = requests.post(
        f"https://api.elevenlabs.io/v1/text-to-speech/{voice_id}/with-timestamps",
        headers={"xi-api-key": os.environ["ELEVENLABS_API_KEY"]},
        json={"text": text, "model_id": model_id, **({"voice_settings": settings} if settings else {})},
        timeout=300,
    )
    r.raise_for_status()
    data = r.json()
    dest.write_bytes(base64.b64decode(data["audio_base64"]))
    a = data["alignment"]
    return dest, _chars_to_words(a["characters"], a["character_start_times_seconds"], a["character_end_times_seconds"])


def _chars_to_words(chars, starts, ends):
    words, cur, s = [], "", None
    for ch, st, en in zip(chars, starts, ends):
        if ch.isspace():
            if cur:
                words.append((cur, s, prev_end))
            cur, s = "", None
            continue
        if s is None:
            s = st
        cur += ch
        prev_end = en
    if cur:
        words.append((cur, s, prev_end))
    return words


# ---------- dry-run stand-ins (no keys, no cost) ----------

def run(cmd: list[str]) -> None:
    subprocess.run(cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE)


def dry_image(dest: Path, w: int, h: int, label: str) -> Path:
    run(["ffmpeg", "-y", "-f", "lavfi", "-i", f"color=c=0xA893F0:s={w}x{h}", "-frames:v", "1",
         "-vf", f"drawtext=text='{label}':fontcolor=white:fontsize=60:x=(w-tw)/2:y=(h-th)/2", str(dest)])
    return dest


def dry_video(dest: Path, seconds: float, w: int, h: int, label: str) -> Path:
    run(["ffmpeg", "-y", "-f", "lavfi", "-i", f"testsrc2=s={w}x{h}:d={seconds}:r=30",
         "-vf", f"drawtext=text='{label}':fontcolor=white:fontsize=60:x=(w-tw)/2:y=h*0.4",
         "-pix_fmt", "yuv420p", str(dest)])
    return dest


def dry_tts(text: str, dest: Path) -> tuple[Path, list[tuple[str, float, float]]]:
    words = text.split()
    per = 0.35
    run(["ffmpeg", "-y", "-f", "lavfi", "-i", f"sine=frequency=220:duration={len(words) * per + 0.5}",
         "-q:a", "6", str(dest)])
    return dest, [(w, i * per, (i + 1) * per) for i, w in enumerate(words)]
