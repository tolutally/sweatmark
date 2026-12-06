"""Post an approved video to TikTok + Instagram through Upload-Post (one API for both).

Verify the field names against https://docs.upload-post.com before enabling: they may change.
Posting is never automatic unless config.publish.enabled is true AND the video is marked approved.
"""
from __future__ import annotations

import json
import os
from pathlib import Path

import requests


def publish(video_dir: Path, cfg: dict) -> dict:
    meta = json.loads((video_dir / "meta.json").read_text())
    if meta.get("status") != "approved":
        raise RuntimeError(f"{video_dir.name} is not approved (status={meta.get('status')}).")
    pub = cfg["publish"]
    caption = meta["caption"] + "\n\n" + " ".join(f"#{t}" for t in meta["hashtags"])
    data = [("user", pub["user"]), ("title", caption)]
    data += [("platform[]", p) for p in pub["platforms"]]
    # Ask the platforms to show their AI-generated label (TikTok: AIGC flag).
    data += [("is_aigc", "true")]
    with open(video_dir / f"final_{meta.get('variant', 'a')}.mp4", "rb") as f:
        r = requests.post("https://api.upload-post.com/api/upload",
                          headers={"Authorization": f"Apikey {os.environ['UPLOAD_POST_API_KEY']}"},
                          data=data, files={"video": f}, timeout=600)
    r.raise_for_status()
    meta["status"] = "posted"
    meta["publish_response"] = r.json()
    (video_dir / "meta.json").write_text(json.dumps(meta, indent=2))
    return meta["publish_response"]
